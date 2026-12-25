{ self, lib, ... }:
let
  keepLong = [
    "--keep-daily 7"
    "--keep-weekly 4"
    "--keep-monthly 12"
    "--keep-yearly 2"
  ];

  timer = at: {
    OnCalendar = at;
    Persistent = true;
    RandomizedDelaySec = "1h";
  };

  hostKeyOf = config: (builtins.head config.services.openssh.hostKeys).path;

  offsiteJob =
    config: name:
    let
      inherit (config.restic.offsite) user;
      target = "${user}@${user}.your-storagebox.de";
    in
    {
      repository = "sftp:${target}:${name}";
      passwordFile = config.sops.secrets."services/restic/offsite-password".path;
      initialize = true;
      runCheck = true;

      extraOptions = [ "sftp.command='ssh ${target} -i ${hostKeyOf config} -p 23 -s sftp'" ];
    };
in
{
  flake.modules.nixos.restic-offsite =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib) mkOption types;

      cfg = config.restic.offsite;

      mountpointOf =
        dataset:
        let
          parts = lib.splitString "/" dataset;
          spec =
            config.disko.devices.zpool.${builtins.head parts}.datasets.${lib.concatStringsSep "/" (lib.tail parts)};
        in
        if spec.options.mountpoint or null == "legacy" then spec.mountpoint else spec.options.mountpoint;

      snapshotted = lib.filterAttrs (_: repo: repo.dataset != null) cfg.repos;

      verified = lib.filterAttrs (_: repo: repo.sanity != null) cfg.repos;

      base = repo: lib.removeSuffix "/" repo.mountpoint;

      inSnapshot =
        repo: path:
        if repo.dataset == null then
          path
        else
          "${base repo}/.zfs/snapshot/restic${lib.removePrefix (base repo) path}";

      repoJob =
        name: repo:
        offsiteJob config name
        // {
          paths = map (inSnapshot repo) repo.paths;
          exclude = map (inSnapshot repo) repo.exclude;
          inherit (repo) pruneOpts;
          timerConfig = timer repo.at;
        }
        // lib.optionalAttrs (repo.dataset != null) {
          backupPrepareCommand = ''
            zfs destroy ${repo.dataset}@restic 2>/dev/null || true
            zfs snapshot ${repo.dataset}@restic
          '';

          backupCleanupCommand = "zfs destroy ${repo.dataset}@restic";
        };

      retry = {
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

      options.restic.offsite = {
        user = mkOption {
          type = types.str;
          description = "Hetzner Storage Box sub-account holding this host's offsite repositories.";
        };

        repos = mkOption {
          type = types.attrsOf (
            types.submodule (
              { config, ... }:
              {
                options = {
                  dataset = mkOption {
                    type = types.nullOr types.str;
                    default = null;
                    example = "tank/photos";
                    description = "ZFS dataset to snapshot for the run; paths and excludes are then read from the snapshot.";
                  };

                  mountpoint = mkOption {
                    type = types.str;
                    default = mountpointOf config.dataset;
                    defaultText = "the dataset's mountpoint in the disko layout";
                    description = "Where the dataset is mounted.";
                  };

                  paths = mkOption {
                    type = types.listOf types.str;
                    default = lib.optional (config.dataset != null) config.mountpoint;
                    defaultText = "the whole dataset, when one is set";
                    description = "Live paths to back up.";
                  };

                  exclude = mkOption {
                    type = types.listOf types.str;
                    default = [ ];
                    description = "Live paths to leave out.";
                  };

                  at = mkOption {
                    type = types.str;
                    example = "03:00";
                    description = "systemd calendar event of the backup run.";
                  };

                  pruneOpts = mkOption {
                    type = types.listOf types.str;
                    default = keepLong;
                    description = "Retention passed to restic forget.";
                  };

                  sanity = mkOption {
                    type = types.nullOr (
                      types.submodule {
                        options = {
                          minSize = mkOption {
                            type = types.ints.unsigned;
                            description = "Smallest restore size in bytes the latest snapshot may have; 0 skips the check.";
                          };

                          maxAgeDays = mkOption {
                            type = types.ints.positive;
                            description = "Oldest the latest snapshot may be, in days.";
                          };
                        };
                      }
                    );
                    default = null;
                    description = "Thresholds for the daily sanity check. A repository that sets them is also read-verified in monthly subsets.";
                  };
                };
              }
            )
          );
          default = { };
          description = "Offsite repositories keyed by name, each backed up by restic-backups-offsite-<name>.";
        };
      };

      config = {
        assertions = lib.concatLists (
          lib.mapAttrsToList (
            name: repo:
            map (path: {
              assertion = lib.hasPrefix (base repo) path;
              message = "restic.offsite.repos.${name}: ${path} is outside ${repo.dataset} (${repo.mountpoint}).";
            }) (repo.paths ++ repo.exclude)
          ) snapshotted
        );

        programs.ssh.knownHosts."[${cfg.user}.your-storagebox.de]:23".publicKey =
          "ssh-rsa AAAAB3NzaC1yc2EAAAABIwAAAQEA5EB5p/5Hp3hGW1oHok+PIOH9Pbn7cnUiGmUEBrCVjnAw+HrKyN8bYVV0dIGllswYXwkG/+bgiBlE6IVIBAq+JwVWu1Sss3KarHY3OvFJUXZoZyRRg/Gc/+LRCE7lyKpwWQ70dbelGRyyJFH36eNv6ySXoUYtGkwlU5IVaHPApOxe4LHPZa/qhSRbPo2hwoh0orCtgejRebNtW5nlx00DNFgsvn8Svz2cIYLxsPVzKgUxs8Zxsxgn+Q/UvR7uq4AbAhyBMLxv7DjJ1pc7PJocuTno2Rw9uMZi1gkjbnmiOh6TTXIEWbnroyIhwc8555uto9melEUmWNQ+C+PwAK+MPw==";

        services.restic.backups = lib.mapAttrs' (
          name: repo: lib.nameValuePair "offsite-${name}" (repoJob name repo)
        ) cfg.repos;

        systemd.timers = lib.mkIf (verified != { }) {
          restic-check.timerConfig = {
            Persistent = true;
            RandomizedDelaySec = "1h";
          };

          restic-sanity.timerConfig = {
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
        };

        systemd.services = lib.mkMerge [
          (lib.mapAttrs' (
            name: _: lib.nameValuePair "restic-backups-${name}" retry
          ) config.services.restic.backups)

          (lib.mapAttrs' (
            name: _: lib.nameValuePair "restic-backups-offsite-${name}" { path = [ config.boot.zfs.package ]; }
          ) snapshotted)

          (lib.mkIf (verified != { }) {
            restic-check = {
              description = "Verify a rotating subset of the offsite repository data";
              startAt = "*-*-01 12:00";
              onFailure = [ "notify-failure@%N.service" ];

              serviceConfig.Type = "oneshot";

              script = ''
                subset="$(date +%-m)/12"

                for repo in ${lib.concatStringsSep " " (lib.attrNames verified)}; do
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
                  lib.mapAttrsToList (
                    name: repo: "check ${name} ${toString repo.sanity.minSize} ${toString repo.sanity.maxAgeDays}"
                  ) verified
                )}

                exit $status
              '';
            };
          })
        ];

        sops.secrets."services/restic/offsite-password".sopsFile = config.sops.hostSecretsFile;
      };
    };

  flake.modules.nixos.restic-persistent =
    { config, ... }:
    let
      hostname = config.networking.hostName;
    in
    {
      imports = [ self.modules.nixos.restic-offsite ];

      services.restic.backups = {
        persistent = {
          repository = "sftp:restic-${hostname}@mimir.shrimphouse.xyz:/srv/backups/restic/${hostname}";
          passwordFile = config.sops.secrets."services/restic/password".path;
          initialize = true;

          paths = [ "/persistent" ];

          extraOptions = [
            "sftp.command='ssh restic-${hostname}@mimir.shrimphouse.xyz -i ${hostKeyOf config} -s sftp'"
          ];

          pruneOpts = [
            "--keep-daily 7"
            "--keep-weekly 4"
            "--keep-monthly 6"
          ];

          timerConfig = timer "daily";
        };

        offsite = offsiteJob config "persistent" // {
          inherit (config.services.restic.backups.persistent) paths exclude;
          pruneOpts = keepLong;
          timerConfig = timer (lib.mkDefault "21:00");
        };
      };

      sops.secrets."services/restic/password".sopsFile = config.sops.hostSecretsFile;
    };
}
