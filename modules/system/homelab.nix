{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  cfg = config.homelab;
in
{
  options.homelab = {
    domain = mkOption {
      type = types.str;
      description = "Domain the homelab's hosts and services live under.";
    };

    adminAddress = mkOption {
      type = types.str;
      description = "Recipient of system alerts.";
    };

    mail = {
      senderDomain = mkOption {
        type = types.str;
        description = "Domain of the sender addresses used for system and service mail.";
      };

      relay = {
        host = mkOption {
          type = types.str;
          description = "SMTP relay that hosts and services send through, over implicit TLS.";
        };

        port = mkOption {
          type = types.port;
          description = "Port of the SMTP relay.";
        };

        username = mkOption {
          type = types.str;
          description = "Login on the SMTP relay; each sender has its own password secret.";
        };
      };
    };
  };

  config.homelab = {
    domain = "shrimphouse.xyz";
    adminAddress = "admin@${cfg.domain}";

    mail = {
      senderDomain = "mail.${cfg.domain}";

      relay = {
        host = "smtp.tem.scaleway.com";
        port = 465;
        username = "608deeb4-b226-44f7-bb38-4354d8029c7e";
      };
    };
  };
}
