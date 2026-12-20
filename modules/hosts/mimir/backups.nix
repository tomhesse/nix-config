{ self, ... }:
{
  configurations.nixos.mimir.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = "u591202-sub1";
      target = "${user}@${user}.your-storagebox.de";
      hostKey = (builtins.head config.services.openssh.hostKeys).path;

      rootSnapshot = "/.zfs/snapshot/restic";
      inRootSnapshot = path: rootSnapshot + path;

      jellyfin = config.services.jellyfin.dataDir;
      navidrome = config.services.navidrome.settings.DataFolder;

      musicDataset = "tank/data/music";
      musicDir = config.disko.devices.zpool.tank.datasets."data/music".options.mountpoint;

      documentsExport = config.disko.devices.zpool.tank.datasets.documents.options.mountpoint + "/export";

      homeassistantDataset = "tank/backups/homeassistant";
      homeassistantDir =
        config.disko.devices.zpool.tank.datasets."backups/homeassistant".options.mountpoint;

      photosDataset = "tank/photos";
      photosSnapshot =
        config.disko.devices.zpool.tank.datasets.photos.options.mountpoint + "/.zfs/snapshot/restic";

      unifiDataset = "tank/backups/unifi";
      unifiDir = config.disko.devices.zpool.tank.datasets."backups/unifi".options.mountpoint;

      kib = 1024;
      mib = 1024 * kib;
      gib = 1024 * mib;

      sanity = {
        documents = {
          minSize = 0;
          maxAgeDays = 2;
        };

        services = {
          minSize = gib;
          maxAgeDays = 2;
        };

        homeassistant = {
          minSize = 512 * mib;
          maxAgeDays = 2;
        };

        music = {
          minSize = 10 * gib;
          maxAgeDays = 9;
        };

        photos = {
          minSize = 4 * gib;
          maxAgeDays = 2;
        };

        unifi = {
          minSize = 256 * kib;
          maxAgeDays = 2;
        };
      };

      offsite = name: {
        repository = "sftp:${target}:${name}";
        passwordFile = config.sops.secrets."services/restic/offsite-password".path;
        initialize = true;
        runCheck = true;

        extraOptions = [ "sftp.command='ssh ${target} -i ${hostKey} -p 23 -s sftp'" ];
      };

      snapshotCommands = dataset: {
        backupPrepareCommand = ''
          zfs destroy ${dataset}@restic 2>/dev/null || true
          zfs snapshot ${dataset}@restic
        '';

        backupCleanupCommand = "zfs destroy ${dataset}@restic";
      };

      resticService = {
        path = [ config.boot.zfs.package ];
        onFailure = [ "notify-failure@%N.service" ];
        startLimitBurst = 3;
        startLimitIntervalSec = 12 * 60 * 60;
        serviceConfig = {
          Restart = "on-failure";
          RestartMode = "direct";
          RestartSec = "5min";
        };
      };
    in
    {
      imports = [ self.modules.nixos.notify-failure ];

      programs.ssh.knownHosts."[${user}.your-storagebox.de]:23".publicKey =
        "ssh-rsa AAAAB3NzaC1yc2EAAAABIwAAAQEA5EB5p/5Hp3hGW1oHok+PIOH9Pbn7cnUiGmUEBrCVjnAw+HrKyN8bYVV0dIGllswYXwkG/+bgiBlE6IVIBAq+JwVWu1Sss3KarHY3OvFJUXZoZyRRg/Gc/+LRCE7lyKpwWQ70dbelGRyyJFH36eNv6ySXoUYtGkwlU5IVaHPApOxe4LHPZa/qhSRbPo2hwoh0orCtgejRebNtW5nlx00DNFgsvn8Svz2cIYLxsPVzKgUxs8Zxsxgn+Q/UvR7uq4AbAhyBMLxv7DjJ1pc7PJocuTno2Rw9uMZi1gkjbnmiOh6TTXIEWbnroyIhwc8555uto9melEUmWNQ+C+PwAK+MPw==";

      services.restic.backups = {
        offsite-services =
          offsite "services"
          // snapshotCommands "rpool/root"
          // {
            paths = map inRootSnapshot [
              config.services.postgresqlBackup.location
              jellyfin
              navidrome
              config.nixflix.seerr.dataDir
            ];

            exclude = map inRootSnapshot [
              "${jellyfin}/data/attachments"
              "${jellyfin}/data/subtitles"
              "${jellyfin}/log"
              "${jellyfin}/metadata"
              "${jellyfin}/plugins"
              "${navidrome}/cache"
            ];

            pruneOpts = [
              "--keep-daily 7"
              "--keep-weekly 4"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            timerConfig = {
              OnCalendar = "03:00";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };

        offsite-documents = offsite "documents" // {
          paths = [ documentsExport ];

          backupPrepareCommand = "${config.systemd.package}/bin/systemctl start paperless-exporter.service";

          pruneOpts = [
            "--keep-daily 7"
            "--keep-weekly 4"
            "--keep-monthly 12"
            "--keep-yearly 2"
          ];

          timerConfig = {
            OnCalendar = "04:00";
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
        };

        offsite-photos =
          offsite "photos"
          // snapshotCommands photosDataset
          // {
            paths = [ photosSnapshot ];

            exclude = [
              "${photosSnapshot}/encoded-video"
              "${photosSnapshot}/thumbs"
            ];

            pruneOpts = [
              "--keep-daily 7"
              "--keep-weekly 4"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            timerConfig = {
              OnCalendar = "05:00";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };

        offsite-homeassistant =
          offsite "homeassistant"
          // snapshotCommands homeassistantDataset
          // {
            paths = [ "${homeassistantDir}/.zfs/snapshot/restic" ];

            pruneOpts = [
              "--keep-daily 7"
              "--keep-weekly 4"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            timerConfig = {
              OnCalendar = "06:30";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };

        offsite-unifi =
          offsite "unifi"
          // snapshotCommands unifiDataset
          // {
            paths = [ "${unifiDir}/.zfs/snapshot/restic" ];

            pruneOpts = [
              "--keep-daily 7"
              "--keep-weekly 4"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            timerConfig = {
              OnCalendar = "07:00";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };

        offsite-music =
          offsite "music"
          // snapshotCommands musicDataset
          // {
            paths = [ "${musicDir}/.zfs/snapshot/restic" ];

            pruneOpts = [
              "--keep-weekly 8"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];

            timerConfig = {
              OnCalendar = "Sun 02:00";
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };
      };

      services.paperless.exporter = {
        enable = true;
        directory = documentsExport;
        onCalendar = null;
      };

      systemd = {
        timers = {
          restic-check.timerConfig = {
            Persistent = true;
            RandomizedDelaySec = "1h";
          };

          restic-sanity.timerConfig = {
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
        };

        services = {
          paperless-exporter.serviceConfig.Type = "oneshot";

          restic-backups-offsite-documents = resticService;

          restic-backups-offsite-homeassistant = resticService;

          restic-backups-offsite-music = resticService;

          restic-backups-offsite-photos = resticService;

          restic-backups-offsite-services = resticService;

          restic-backups-offsite-unifi = resticService;

          restic-check = {
            description = "Verify a rotating subset of the offsite repository data";
            startAt = "*-*-01 12:00";
            onFailure = [ "notify-failure@%N.service" ];

            serviceConfig.Type = "oneshot";

            script = ''
              subset="$(date +%-m)/12"

              for repo in ${lib.concatStringsSep " " (lib.attrNames sanity)}; do
                /run/current-system/sw/bin/restic-offsite-"$repo" check --read-data-subset="$subset"
              done
            '';
          };

          restic-sanity = {
            description = "Assert the offsite repositories still hold real data";
            startAt = "09:00";
            onFailure = [ "notify-failure@%N.service" ];
            path = [ pkgs.jq ];

            serviceConfig.Type = "oneshot";

            script = ''
              status=0

              check() {
                repo="$1"
                min_size="$2"
                max_age="$3"
                restic="/run/current-system/sw/bin/restic-offsite-$repo"

                time=$("$restic" snapshots latest --json | jq -r '.[0].time // empty') || time=""
                if [ -z "$time" ]; then
                  echo "$repo: no snapshots" >&2
                  status=1
                  return
                fi

                age=$(( ( $(date +%s) - $(date -d "$time" +%s) ) / 86400 ))
                if [ "$age" -gt "$max_age" ]; then
                  echo "$repo: newest snapshot is $age days old, limit $max_age" >&2
                  status=1
                fi

                size=$("$restic" stats latest --mode restore-size --json | jq -r '.total_size') || size=0
                if [ "$min_size" -gt 0 ] && [ "$size" -lt "$min_size" ]; then
                  echo "$repo: latest snapshot holds $size bytes, floor $min_size" >&2
                  status=1
                fi
              }

              ${lib.concatStringsSep "\n" (
                lib.mapAttrsToList (repo: t: "check ${repo} ${toString t.minSize} ${toString t.maxAgeDays}") sanity
              )}

              exit $status
            '';
          };
        };
      };

      sops.secrets."services/restic/offsite-password".sopsFile = config.sops.hostSecretsFile;
    };
}
