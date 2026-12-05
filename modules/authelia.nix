{ self, ... }:
{
  flake.modules.nixos.authelia =
    { config, lib, ... }:
    let
      domain = "shrimphouse.xyz";

      address = "127.0.0.1:9091";
    in
    {
      imports = [
        self.modules.nixos.lldap
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      options.authelia = {
        adminDomains = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Hostnames that require two-factor authentication for the admins group.";
        };

        nginxAuthRequest = lib.mkOption {
          type = lib.types.lines;
          readOnly = true;
          description = "Directives that put an nginx location behind authelia, for its extraConfig.";
          default = ''
            auth_request /internal/authelia/authz;

            auth_request_set $user $upstream_http_remote_user;
            auth_request_set $groups $upstream_http_remote_groups;
            auth_request_set $name $upstream_http_remote_name;
            auth_request_set $email $upstream_http_remote_email;

            proxy_set_header Remote-User $user;
            proxy_set_header Remote-Groups $groups;
            proxy_set_header Remote-Name $name;
            proxy_set_header Remote-Email $email;

            auth_request_set $redirection_url $upstream_http_location;
            error_page 401 =302 $redirection_url;
          '';
        };
      };

      config = {
        lldap = {
          groups = [
            "admins"
            "users"
          ];

          serviceAccounts.authelia = {
            email = "authelia@${domain}";
            groups = [ "lldap_strict_readonly" ];
            password_file = config.sops.secrets."services/authelia/ldap-password".path;
          };
        };

        services = {
          authelia.instances.main = {
            enable = true;

            secrets = {
              jwtSecretFile = config.sops.secrets."services/authelia/reset-jwt-secret".path;
              storageEncryptionKeyFile = config.sops.secrets."services/authelia/storage-encryption-key".path;
              sessionSecretFile = config.sops.secrets."services/authelia/session-secret".path;
            };

            environmentVariables = {
              AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE =
                config.sops.secrets."services/authelia/ldap-password".path;
              AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = config.sops.secrets."services/authelia/smtp-password".path;
            };

            settings = {
              theme = "auto";

              default_2fa_method = "totp";

              log = {
                level = "info";
                format = "text";
              };

              ntp.address = "udp://${builtins.head config.networking.timeServers}:123";

              server.address = "tcp://${address}/";

              totp.issuer = domain;

              authentication_backend = {
                password_change.disable = true;
                password_reset.custom_url = "https://users.${domain}/reset-password/step1";

                ldap = {
                  implementation = "lldap";
                  address = "ldap://localhost:${toString config.services.lldap.settings.ldap_port}";
                  base_dn = config.services.lldap.settings.ldap_base_dn;
                  user = "uid=authelia,ou=people,${config.services.lldap.settings.ldap_base_dn}";
                  users_filter = "(&(|({username_attribute}={input})({mail_attribute}={input}))(objectClass=person)(memberOf=cn=users,ou=groups,${config.services.lldap.settings.ldap_base_dn}))";
                };
              };

              access_control =
                if config.authelia.adminDomains == [ ] then
                  { default_policy = "two_factor"; }
                else
                  {
                    default_policy = "deny";

                    rules = [
                      {
                        domain = lib.sort lib.lessThan config.authelia.adminDomains;
                        subject = [ "group:admins" ];
                        policy = "two_factor";
                      }
                    ];
                  };

              session = {
                cookies = [
                  {
                    inherit domain;
                    authelia_url = "https://auth.${domain}";
                  }
                ];

                redis.host = config.services.redis.servers.authelia.unixSocket;
              };

              storage.postgres = {
                address = "unix:///run/postgresql";
                database = config.services.authelia.instances.main.user;
                username = config.services.authelia.instances.main.user;
              };

              notifier.smtp = {
                address = "submissions://smtp.tem.scaleway.com:465";
                username = "608deeb4-b226-44f7-bb38-4354d8029c7e";
                sender = "Authelia <authelia@mail.${domain}>";
              };
            };
          };

          redis.servers.authelia = {
            enable = true;

            # authelia hardens with PrivateUsers, which leaves a supplementary gid
            # unmapped, so the socket is group-owned by its only client instead.
            group = config.services.authelia.instances.main.group;
          };

          postgresql = {
            ensureDatabases = [ config.services.authelia.instances.main.user ];

            ensureUsers = [
              {
                name = config.services.authelia.instances.main.user;
                ensureDBOwnership = true;
              }
            ];
          };

          nginx.virtualHosts = lib.mkMerge [
            {
              "auth.${domain}" = {
                useACMEHost = domain;
                forceSSL = true;

                locations."/" = {
                  proxyPass = "http://${address}";
                  proxyWebsockets = true;
                };
              };
            }

            (lib.genAttrs config.authelia.adminDomains (_: {
              locations."/internal/authelia/authz" = {
                proxyPass = "http://${address}/api/authz/auth-request";

                extraConfig = ''
                  internal;

                  proxy_pass_request_body off;
                  proxy_set_header Content-Length "";

                  proxy_set_header X-Original-Method $request_method;
                  proxy_set_header X-Original-URL $scheme://$http_host$request_uri;
                '';
              };
            }))
          ];
        };

        systemd.services."authelia-${config.services.authelia.instances.main.name}" = {
          after = [
            "lldap.service"
            "postgresql.target"
            "redis-authelia.service"
          ];

          requires = [
            "lldap.service"
            "postgresql.target"
            "redis-authelia.service"
          ];
        };

        sops.secrets =
          let
            autheliaSecret = {
              sopsFile = ./hosts/${config.networking.hostName}/secrets/nixos.yaml;
              owner = config.services.authelia.instances.main.user;
              restartUnits = [ "authelia-${config.services.authelia.instances.main.name}.service" ];
            };
          in
          {
            "services/authelia/ldap-password" = autheliaSecret;
            "services/authelia/reset-jwt-secret" = autheliaSecret;
            "services/authelia/session-secret" = autheliaSecret;
            "services/authelia/smtp-password" = autheliaSecret;
            "services/authelia/storage-encryption-key" = autheliaSecret;
          };
      };
    };
}
