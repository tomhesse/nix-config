{ config, self, ... }:
let
  inherit (config.homelab) domain;
in
{
  flake.modules.nixos.restic =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib) mkOption types;

      cfg = config.restic;

      hostKey = (builtins.head config.services.openssh.hostKeys).path;

      storageBox = "${cfg.hetzner.user}.your-storagebox.de";

      locations = {
        hetzner = rec {
          login = "${cfg.hetzner.user}@${storageBox}";
          sshCommand = "ssh ${login} -i ${hostKey} -p 23 -s sftp";
          passwordSecret = "services/restic/offsite-password";
          runCheck = true;
        };

        mimir = rec {
          login = "restic-${config.networking.hostName}@mimir.${domain}";
          sshCommand = "ssh ${login} -i ${hostKey} -s sftp";
          passwordSecret = "services/restic/password";
          runCheck = false;
        };
      };

      mountpointOf =
        dataset:
        let
          parts = lib.splitString "/" dataset;
          spec =
            config.disko.devices.zpool.${builtins.head parts}.datasets.${lib.concatStringsSep "/" (lib.tail parts)};
        in
        if spec.options.mountpoint or null == "legacy" then spec.mountpoint else spec.options.mountpoint;

      reposOption =
        { location, pruneOpts }:
        mkOption {
          type = types.attrsOf (
            types.submodule (
              { name, config, ... }:
              {
                options = {
                  path = mkOption {
                    type = types.str;
                    default = name;
                    description = "Repository path on the ${location} server, relative to the login directory unless absolute.";
                  };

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
                    default = pruneOpts;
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
          description = "Repositories on ${location} keyed by name, each backed up by restic-backups-${location}-<name>.";
        };

      repos = lib.concatMapAttrs (
        location: _: lib.mapAttrs' (name: lib.nameValuePair "${location}-${name}") cfg.${location}.repos
      ) locations;

      usedLocations = lib.filterAttrs (location: _: cfg.${location}.repos != { }) locations;

      snapshotted = lib.filterAttrs (_: repo: repo.dataset != null) repos;

      verified = lib.filterAttrs (_: repo: repo.sanity != null) repos;

      base = repo: lib.removeSuffix "/" repo.mountpoint;

      inSnapshot =
        repo: path:
        if repo.dataset == null then
          path
        else
          "${base repo}/.zfs/snapshot/restic${lib.removePrefix (base repo) path}";

      job =
        location: repo:
        let
          inherit (locations.${location}) login sshCommand passwordSecret;
        in
        {
          repository = "sftp:${login}:${repo.path}";
          passwordFile = config.sops.secrets.${passwordSecret}.path;
          initialize = true;
          inherit (locations.${location}) runCheck;

          extraOptions = [ "sftp.command='${sshCommand}'" ];

          paths = map (inSnapshot repo) repo.paths;
          exclude = map (inSnapshot repo) repo.exclude;
          inherit (repo) pruneOpts;

          timerConfig = {
            OnCalendar = repo.at;
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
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

      options.restic = {
        hetzner = {
          user = mkOption {
            type = types.str;
            description = "Hetzner Storage Box sub-account holding this host's repositories.";
          };

          repos = reposOption {
            location = "hetzner";
            pruneOpts = [
              "--keep-daily 7"
              "--keep-weekly 4"
              "--keep-monthly 12"
              "--keep-yearly 2"
            ];
          };
        };

        mimir.repos = reposOption {
          location = "mimir";
          pruneOpts = [
            "--keep-daily 7"
            "--keep-weekly 4"
            "--keep-monthly 6"
          ];
        };
      };

      config = {
        assertions = lib.concatLists (
          lib.mapAttrsToList (
            name: repo:
            map (path: {
              assertion = lib.hasPrefix (base repo) path;
              message = "restic repository ${name}: ${path} is outside ${repo.dataset} (${repo.mountpoint}).";
            }) (repo.paths ++ repo.exclude)
          ) snapshotted
        );

        programs.ssh.knownHosts = lib.mkIf (usedLocations ? hetzner) {
          "[${storageBox}]:23".publicKey =
            "ssh-rsa AAAAB3NzaC1yc2EAAAABIwAAAQEA5EB5p/5Hp3hGW1oHok+PIOH9Pbn7cnUiGmUEBrCVjnAw+HrKyN8bYVV0dIGllswYXwkG/+bgiBlE6IVIBAq+JwVWu1Sss3KarHY3OvFJUXZoZyRRg/Gc/+LRCE7lyKpwWQ70dbelGRyyJFH36eNv6ySXoUYtGkwlU5IVaHPApOxe4LHPZa/qhSRbPo2hwoh0orCtgejRebNtW5nlx00DNFgsvn8Svz2cIYLxsPVzKgUxs8Zxsxgn+Q/UvR7uq4AbAhyBMLxv7DjJ1pc7PJocuTno2Rw9uMZi1gkjbnmiOh6TTXIEWbnroyIhwc8555uto9melEUmWNQ+C+PwAK+MPw==";
        };

        services.restic.backups = lib.concatMapAttrs (
          location: _:
          lib.mapAttrs' (
            name: repo: lib.nameValuePair "${location}-${name}" (job location repo)
          ) cfg.${location}.repos
        ) locations;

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
            name: _: lib.nameValuePair "restic-backups-${name}" { path = [ config.boot.zfs.package ]; }
          ) snapshotted)

          (lib.mkIf (verified != { }) {
            restic-check = {
              description = "Verify a rotating subset of the checked repositories' data";
              startAt = "*-*-01 12:00";
              onFailure = [ "notify-failure@%N.service" ];

              serviceConfig.Type = "oneshot";

              script = ''
                subset="$(date +%-m)/12"

                for repo in ${lib.concatStringsSep " " (lib.attrNames verified)}; do
                  /run/current-system/sw/bin/restic-"$repo" check --read-data-subset="$subset"
                done
              '';
            };

            restic-sanity = {
              description = "Assert the checked repositories still hold real data";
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
                  restic="/run/current-system/sw/bin/restic-$repo"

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

        sops.secrets = lib.mapAttrs' (
          _: location: lib.nameValuePair location.passwordSecret { sopsFile = config.sops.hostSecretsFile; }
        ) usedLocations;
      };
    };
}
