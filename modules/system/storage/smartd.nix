{ config, self, ... }:
let
  inherit (config.homelab) adminAddress mail;
in
{
  flake.modules.nixos.smartd = {
    imports = [ self.modules.nixos.msmtp ];

    services.smartd = {
      enable = true;
      defaults.monitored = "-a -o on -S on -R 5 -R 197 -s (S/../.././05|L/../../3/06)";
      notifications.mail = {
        enable = true;
        recipient = adminAddress;
        sender = "smartd@${mail.senderDomain}";
      };
    };
  };
}
