{
  configurations.nixos.mimir.module =
    { config, ... }:
    {
      services.paperless.mediaDir =
        config.disko.devices.zpool.tank.datasets.documents.options.mountpoint + "/media";
    };
}
