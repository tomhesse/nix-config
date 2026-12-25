{ config, ... }:
let
  inherit (config.homelab) mail;
in
{
  flake.modules.nixos.msmtp =
    { config, ... }:
    {
      programs.msmtp = {
        enable = true;
        setSendmail = true;
        defaults = {
          auth = true;
          tls = true;
          tls_starttls = false;
        };
        accounts.default = {
          inherit (mail.relay) host port;
          from = "${config.networking.hostName}@${mail.senderDomain}";
          user = mail.relay.username;
          passwordeval = "/run/current-system/sw/bin/cat ${
            config.sops.secrets."services/msmtp/password".path
          }";
        };
      };

      sops.secrets."services/msmtp/password" = {
        sopsFile = config.sops.hostSecretsFile;
      };
    };
}
