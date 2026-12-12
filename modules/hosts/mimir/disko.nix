{
  flake.diskoConfigurations.mimir =
    let
      esp = mountpoint: {
        size = "2G";
        type = "EF00";
        content = {
          type = "filesystem";
          format = "vfat";
          inherit mountpoint;
          mountOptions = [
            "umask=0077"
            "nofail"
          ];
        };
      };

      zfsPartition = pool: {
        size = "100%";
        content = {
          type = "zfs";
          inherit pool;
        };
      };

      zfsDisk = pool: device: {
        type = "disk";
        inherit device;
        content = {
          type = "gpt";
          partitions.zfs = zfsPartition pool;
        };
      };

      dataset = options: {
        type = "zfs_fs";
        inherit options;
      };

      container =
        options:
        dataset (
          {
            canmount = "off";
          }
          // options
        );

      legacy = mountpoint: {
        type = "zfs_fs";
        options.mountpoint = "legacy";
        inherit mountpoint;
      };

      poolOptions = compression: {
        acltype = "posixacl";
        atime = "off";
        canmount = "off";
        inherit compression;
        mountpoint = "none";
        xattr = "sa";
      };
    in
    {
      disko.devices = {
        disk = {
          ssd0 = {
            type = "disk";
            device = "/dev/disk/by-id/wwn-0x5002538f5531e4d4";
            content = {
              type = "gpt";
              partitions = {
                esp = esp "/boot1";
                zfs = zfsPartition "rpool";
              };
            };
          };

          ssd1 = {
            type = "disk";
            device = "/dev/disk/by-id/wwn-0x5002538f5531e4d5";
            content = {
              type = "gpt";
              partitions = {
                esp = esp "/boot2";
                zfs = zfsPartition "rpool";
              };
            };
          };

          tank0 = zfsDisk "tank" "/dev/disk/by-id/wwn-0x50014ee2bd7a3148";
          tank1 = zfsDisk "tank" "/dev/disk/by-id/wwn-0x50014ee268245adf";
          tank2 = zfsDisk "tank" "/dev/disk/by-id/wwn-0x50014ee212cf014b";
          tank3 = zfsDisk "tank" "/dev/disk/by-id/wwn-0x50014ee2bd7a3757";
        };

        zpool = {
          rpool = {
            type = "zpool";
            mode = "mirror";
            options.ashift = "12";
            rootFsOptions = poolOptions "zstd";

            datasets = {
              root = legacy "/";
              nix = legacy "/nix";

              reserved = container {
                mountpoint = "none";
                refreservation = "44G";
              };
            };
          };

          tank = {
            type = "zpool";
            mode = "raidz1";
            options.ashift = "12";
            rootFsOptions = poolOptions "off";

            datasets = {
              backups = container {
                mountpoint = "/srv/backups";
              };

              "backups/homeassistant" = dataset {
                mountpoint = "/srv/backups/homeassistant";
                recordsize = "1M";
                refquota = "10G";
              };

              "backups/restic" = container {
                mountpoint = "/srv/backups/restic";
                recordsize = "1M";
              };

              "backups/restic/loki" = dataset {
                mountpoint = "/srv/backups/restic/loki";
              };

              "backups/restic/tyr" = dataset {
                mountpoint = "/srv/backups/restic/tyr";
              };

              "backups/timemachine" = container {
                mountpoint = "/srv/backups/timemachine";
                recordsize = "1M";
              };

              "backups/timemachine/macmini" = dataset {
                mountpoint = "/srv/backups/timemachine/macmini";
                refquota = "1100G";
              };

              "backups/unifi" = dataset {
                mountpoint = "/srv/backups/unifi";
                refquota = "10G";
              };

              data = dataset {
                mountpoint = "/srv/data";
                recordsize = "1M";
              };

              "data/music" = dataset {
                mountpoint = "/srv/data/media/music";
              };

              documents = dataset {
                mountpoint = "/srv/documents";
              };

              photos = dataset {
                mountpoint = "/srv/photos";
                recordsize = "1M";
              };
            };
          };
        };
      };
    };
}
