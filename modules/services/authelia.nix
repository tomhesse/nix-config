{ config, self, ... }:
let
  inherit (config.homelab) domain mail;
in
{
  flake.modules.nixos.authelia =
    { config, lib, ... }:
    let
      address = "127.0.0.1:9091";

      host = "auth.${domain}";

      instance = config.services.authelia.instances.main;

      unit = "authelia-${instance.name}.service";

      hasOidcClients = config.authelia.oidcClients != { };

      oidcGroups = lib.unique (lib.mapAttrsToList (_: client: client.group) config.authelia.oidcClients);

      claimingClients = lib.filterAttrs (_: client: client.claims != { }) config.authelia.oidcClients;

      oidcClaims = lib.mergeAttrsList (lib.mapAttrsToList (_: client: client.claims) claimingClients);

      forwardAuthHosts = lib.attrNames config.authelia.forwardAuthDomains;

      forwardAuthGroups = lib.unique (
        lib.mapAttrsToList (_: domain: domain.group) config.authelia.forwardAuthDomains
      );
    in
    {
      imports = [
        self.modules.nixos.lldap
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      options.authelia = {
        forwardAuthDomains = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options.group = lib.mkOption {
                type = lib.types.str;
                default = "admins";
                description = "lldap group whose members may pass, with two factors.";
              };
            }
          );
          default = { };
          description = "Hostnames put behind authelia's forward auth, each open to one lldap group with two factors.";
        };

        oidcClients = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Name shown on the consent screen.";
                };

                redirectUris = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  description = "Callback URLs the client may redirect to.";
                };

                secretDigest = lib.mkOption {
                  type = lib.types.str;
                  description = "Name of the sops secret holding the hashed client secret, declared by the client.";
                };

                group = lib.mkOption {
                  type = lib.types.str;
                  default = "admins";
                  description = "lldap group whose members may log in, with two factors.";
                };

                claims = lib.mkOption {
                  type = lib.types.attrsOf lib.types.str;
                  default = { };
                  example = {
                    immich_role = "'admins' in groups ? 'admin' : 'user'";
                  };
                  description = "Extra claims computed by an authelia expression over the user's attributes, each released under a scope of its own name.";
                };
              };
            }
          );
          default = { };
          description = "OpenID Connect clients keyed by client ID, each restricted to one lldap group with two factors.";
        };

        issuerUrl = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "https://${host}";
          description = "URL of authelia, the OpenID Connect issuer its clients log in through.";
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
          ]
          ++ oidcGroups
          ++ forwardAuthGroups;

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
            }
            // lib.optionalAttrs hasOidcClients {
              oidcHmacSecretFile = config.sops.secrets."services/authelia/oidc-hmac-secret".path;
              oidcIssuerPrivateKeyFile = config.sops.secrets."services/authelia/oidc-issuer-private-key".path;
            };

            settingsFiles = lib.optional hasOidcClients config.sops.templates."authelia-oidc-clients.yml".path;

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
                if forwardAuthHosts == [ ] then
                  { default_policy = "two_factor"; }
                else
                  {
                    default_policy = "deny";

                    rules = map (group: {
                      domain = lib.attrNames (
                        lib.filterAttrs (_: domain: domain.group == group) config.authelia.forwardAuthDomains
                      );
                      subject = [ "group:${group}" ];
                      policy = "two_factor";
                    }) forwardAuthGroups;
                  };

              definitions = lib.mkIf (oidcClaims != { }) {
                user_attributes = lib.mapAttrs (_: expression: { inherit expression; }) oidcClaims;
              };

              identity_providers.oidc = lib.mkIf hasOidcClients {
                claims_policies = lib.mapAttrs (_: client: {
                  custom_claims = lib.mapAttrs (claim: _: { attribute = claim; }) client.claims;
                }) claimingClients;

                scopes = lib.mapAttrs (claim: _: { claims = [ claim ]; }) oidcClaims;

                authorization_policies = lib.genAttrs oidcGroups (group: {
                  default_policy = "deny";

                  rules = [
                    {
                      subject = "group:${group}";
                      policy = "two_factor";
                    }
                  ];
                });
              };

              session = {
                cookies = [
                  {
                    inherit domain;
                    authelia_url = config.authelia.issuerUrl;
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
                address = "submissions://${mail.relay.host}:${toString mail.relay.port}";
                inherit (mail.relay) username;
                sender = "Authelia <authelia@${mail.senderDomain}>";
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
              ${host} = {
                locations."/" = {
                  proxyPass = "http://${address}";
                  proxyWebsockets = true;
                };
              };
            }

            (lib.genAttrs forwardAuthHosts (_: {
              locations."/".extraConfig = lib.mkAfter config.authelia.nginxAuthRequest;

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
              owner = instance.user;
              restartUnits = [ unit ];
            };
          in
          {
            "services/authelia/ldap-password" = autheliaSecret // {
              restartUnits = [
                unit
                "lldap-bootstrap.service"
              ];
            };
            "services/authelia/reset-jwt-secret" = autheliaSecret;
            "services/authelia/session-secret" = autheliaSecret;
            "services/authelia/smtp-password" = autheliaSecret;
            "services/authelia/storage-encryption-key" = autheliaSecret;
          }
          // lib.optionalAttrs hasOidcClients {
            "services/authelia/oidc-hmac-secret" = autheliaSecret;
            "services/authelia/oidc-issuer-private-key" = autheliaSecret;
          };

        sops.templates."authelia-oidc-clients.yml" = lib.mkIf hasOidcClients {
          owner = instance.user;
          restartUnits = [ unit ];

          content = builtins.toJSON {
            identity_providers.oidc.clients = lib.mapAttrsToList (
              id: client:
              {
                client_id = id;
                client_name = client.name;
                client_secret = config.sops.placeholder.${client.secretDigest};
                public = false;
                authorization_policy = client.group;
                consent_mode = "pre-configured";
                pre_configured_consent_duration = "1 month";
                require_pkce = true;
                pkce_challenge_method = "S256";
                redirect_uris = client.redirectUris;
                scopes = [
                  "openid"
                  "profile"
                  "email"
                  "groups"
                ]
                ++ lib.attrNames client.claims;
                response_types = [ "code" ];
                grant_types = [ "authorization_code" ];
                token_endpoint_auth_method = "client_secret_post";
              }
              // lib.optionalAttrs (client.claims != { }) { claims_policy = id; }
            ) config.authelia.oidcClients;
          };
        };
      };
    };
}
