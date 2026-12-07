{
  configurations.nixos.mimir.module =
    { config, ... }:
    let
      path = config.disko.devices.zpool.tank.datasets."backups/unifi".options.mountpoint;
    in
    {
      systemd.tmpfiles.rules = [ "z ${path} 0700 thesse users -" ];
    };
}
