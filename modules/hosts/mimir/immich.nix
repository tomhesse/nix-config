{
  configurations.nixos.mimir.module =
    { config, ... }:
    {
      services.immich.mediaLocation = config.disko.devices.zpool.tank.datasets.photos.options.mountpoint;
    };
}
