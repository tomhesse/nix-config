{ self, ... }:
{
  configurations.nixos.mimir.module = {
    imports = [ self.modules.nixos.sanoid ];

    services.sanoid.datasets = {
      "rpool/root".useTemplate = [ "system" ];

      "tank/backups/homeassistant".useTemplate = [ "homeassistant" ];

      "tank/backups/restic" = {
        useTemplate = [ "restic" ];
        recursive = true;
      };

      "tank/backups/timemachine" = {
        useTemplate = [ "timemachine" ];
        recursive = true;
      };

      "tank/backups/unifi".useTemplate = [ "unifi" ];

      "tank/data/music".useTemplate = [ "music" ];

      "tank/documents".useTemplate = [ "documents" ];

      "tank/photos".useTemplate = [ "photos" ];
    };
  };
}
