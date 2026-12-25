{ config, self, ... }:
let
  inherit (config.homelab) adminAddress domain mail;
in
{
  flake.modules.nixos.lldap =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      url = "http://localhost:${toString config.services.lldap.settings.http_port}";

      json = pkgs.formats.json { };

      configDir =
        kind: entries:
        pkgs.linkFarm "lldap-${kind}" (
          lib.mapAttrsToList (name: value: {
            name = "${name}.json";
            path = json.generate "lldap-${kind}-${name}.json" value;
          }) entries
        );
    in
    {
      imports = [
        self.modules.nixos.acme
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      options.lldap = {
        groups = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Groups that must exist. Groups absent from this list are deleted.";
        };

        serviceAccounts = lib.mkOption {
          type = lib.types.attrsOf json.type;
          default = { };
          description = ''
            Accounts that services bind with, keyed by username, in
            bootstrap.sh's own schema. People are managed in the web UI and are
            left untouched.
          '';
        };
      };

      config = {
        lldap.groups = [
          "admins"
          "users"
        ];

        services.lldap = {
          enable = true;

          database.type = "postgresql";

          settings = {
            http_url = "https://users.${domain}";

            ldap_base_dn = lib.concatMapStringsSep "," (part: "dc=${part}") (lib.splitString "." domain);
            ldap_user_email = adminAddress;
            ldap_user_pass_file = config.sops.secrets."services/lldap/admin-password".path;
            force_ldap_user_pass_reset = "always";

            jwt_secret_file = config.sops.secrets."services/lldap/jwt-secret".path;
            key_seed_file = config.sops.secrets."services/lldap/key-seed".path;
            key_file = "";

            ldaps_options =
              let
                certDir = config.security.acme.certs.${domain}.directory;
              in
              {
                enabled = true;
                cert_file = "${certDir}/fullchain.pem";
                key_file = "${certDir}/key.pem";
              };

            smtp_options = {
              enable_password_reset = true;
              server = mail.relay.host;
              inherit (mail.relay) port;
              user = mail.relay.username;
              from = "LLDAP <lldap@${mail.senderDomain}>";
              password_file = config.sops.secrets."services/lldap/smtp-password".path;
            };
          };
        };

        security.acme.certs.${domain}.reloadServices = [ "lldap.service" ];

        users.groups.lldap-secrets = { };

        systemd.services = {
          lldap.serviceConfig.SupplementaryGroups = [
            "acme"
            "lldap-secrets"
          ];

          lldap-bootstrap = {
            wantedBy = [ "multi-user.target" ];
            after = [ "lldap.service" ];
            requires = [ "lldap.service" ];

            path = [
              pkgs.curl
              pkgs.jo
              pkgs.jq
            ];

            environment = {
              LLDAP_URL = url;
              LLDAP_ADMIN_USERNAME = config.services.lldap.settings.ldap_user_dn;
              LLDAP_ADMIN_PASSWORD_FILE = config.sops.secrets."services/lldap/admin-password".path;
              LLDAP_SET_PASSWORD_PATH = "${config.services.lldap.package}/bin/lldap_set_password";

              USER_CONFIGS_DIR = configDir "users" (
                lib.mapAttrs (id: account: { inherit id; } // account) config.lldap.serviceAccounts
              );
              GROUP_CONFIGS_DIR = configDir "groups" (
                lib.genAttrs config.lldap.groups (name: {
                  inherit name;
                })
              );

              DO_CLEANUP_GROUPS = "true";
              DO_CLEANUP_GROUP_MEMBERSHIP = "true";
              DO_CLEANUP_USERS = "false";
            };

            serviceConfig = {
              Type = "oneshot";

              # lldap's unit is Type=simple, so it is active before it listens.
              ExecStartPre = "${lib.getExe pkgs.curl} --retry 30 --retry-delay 1 --retry-connrefused -sS -o /dev/null ${url}";

              ExecStart = "${lib.getExe pkgs.bash} ${config.services.lldap.package.src}/scripts/bootstrap.sh";
            };
          };
        };

        services.nginx.virtualHosts."users.${domain}" = {
          useACMEHost = domain;
          forceSSL = true;

          locations."/".proxyPass = url;
        };

        sops.secrets =
          let
            lldapSecret = {
              sopsFile = config.sops.hostSecretsFile;
              group = "lldap-secrets";
              mode = "0440";
              restartUnits = [ "lldap.service" ];
            };
          in
          {
            "services/lldap/admin-password" = lldapSecret;
            "services/lldap/jwt-secret" = lldapSecret;
            "services/lldap/key-seed" = lldapSecret;
            "services/lldap/smtp-password" = lldapSecret;
          };
      };
    };
}
