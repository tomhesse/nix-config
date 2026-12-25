{ config, self, ... }:
let
  inherit (config.homelab) adminAddress mail;
in
{
  flake.modules.nixos.zfs =
    { pkgs, ... }:
    {
      imports = [ self.modules.nixos.msmtp ];

      boot.supportedFilesystems = [ "zfs" ];
      boot.zfs.forceImportRoot = false;

      services.zfs.autoScrub = {
        enable = true;
        interval = "monthly";
      };

      services.zfs.zed = {
        enableMail = false;
        settings = {
          ZED_EMAIL_ADDR = [ adminAddress ];
          ZED_EMAIL_PROG = "${pkgs.msmtp}/bin/msmtp";
          ZED_EMAIL_OPTS = "@ADDRESS@ --set-from-header=auto -f zed@${mail.senderDomain}";
        };
      };
    };
}
