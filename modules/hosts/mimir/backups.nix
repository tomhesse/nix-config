{ self, ... }:
{
  configurations.nixos.mimir.module =
    { config, ... }:
    let
      jellyfin = config.services.jellyfin.dataDir;
      navidrome = config.services.navidrome.settings.DataFolder;
      photos = config.services.immich.mediaLocation;

      documentsExport = config.disko.devices.zpool.tank.datasets.documents.options.mountpoint + "/export";

      kib = 1024;
      mib = 1024 * kib;
      gib = 1024 * mib;
    in
    {
      imports = [ self.modules.nixos.restic ];

      restic.hetzner = {
        user = "u591202-sub1";

        repos = {
          services = {
            dataset = "rpool/root";

            paths = [
              config.services.postgresqlBackup.location
              jellyfin
              navidrome
              config.nixflix.seerr.dataDir
            ];

            exclude = [
              "${jellyfin}/data/attachments"
              "${jellyfin}/data/subtitles"
              "${jellyfin}/log"
              "${jellyfin}/metadata"
              "${jellyfin}/plugins"
              "${navidrome}/cache"
            ];

            at = "03:00";

            sanity = {
              minSize = gib;
              maxAgeDays = 2;
            };
          };

          documents = {
            paths = [ documentsExport ];

            at = "04:00";

            sanity = {
              minSize = 0;
              maxAgeDays = 2;
            };
          };

          photos = {
            dataset = "tank/photos";

            exclude = [
              "${photos}/encoded-video"
              "${photos}/thumbs"
            ];

            at = "05:00";

            sanity = {
              minSize = 4 * gib;
              maxAgeDays = 2;
            };
          };

          homeassistant = {
            dataset = "tank/backups/homeassistant";

            at = "06:30";

            sanity = {
              minSize = 512 * mib;
              maxAgeDays = 2;
            };
          };

          unifi = {
            dataset = "tank/backups/unifi";

            at = "07:00";

            sanity = {
              minSize = 256 * kib;
              maxAgeDays = 2;
            };
          };

          music = {
            dataset = "tank/data/music";

            pruneOpts = [
              "--keep-weekly 8"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            at = "Sun 02:00";

            sanity = {
              minSize = 10 * gib;
              maxAgeDays = 9;
            };
          };
        };
      };

      services.restic.backups.hetzner-documents.backupPrepareCommand =
        "${config.systemd.package}/bin/systemctl start paperless-exporter.service";

      services.paperless.exporter = {
        enable = true;
        directory = documentsExport;
        onCalendar = null;
      };

      systemd.services.paperless-exporter.serviceConfig.Type = "oneshot";
    };
}
