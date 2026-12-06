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

              downloads = dataset {
                compression = "off";
                mountpoint = "/srv/downloads";
                quota = "100G";
                recordsize = "1M";
              };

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
              media = container {
                mountpoint = "/srv/media";
                recordsize = "1M";
              };

              "media/music" = dataset {
                mountpoint = "/srv/media/music";
              };

              "media/video" = container {
                mountpoint = "/srv/media/video";
              };

              "media/video/anime" = container {
                mountpoint = "/srv/media/video/anime";
              };

              "media/video/anime/movies" = dataset {
                mountpoint = "/srv/media/video/anime/movies";
              };

              "media/video/anime/shows" = dataset {
                mountpoint = "/srv/media/video/anime/shows";
              };

              "media/video/movies" = dataset {
                mountpoint = "/srv/media/video/movies";
              };

              "media/video/shows" = dataset {
                mountpoint = "/srv/media/video/shows";
              };
            };
          };
        };
      };
    };
}
