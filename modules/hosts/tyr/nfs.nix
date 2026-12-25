{ config, ... }:
{
  configurations.nixos.tyr.module = {
    fileSystems."/mnt/music" = {
      device = "mimir.${config.homelab.domain}:/srv/data/media/music";
      fsType = "nfs4";
      options = [
        "noauto"
        "x-systemd.automount"
        "x-systemd.idle-timeout=600"
      ];
    };
  };
}
