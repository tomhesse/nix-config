{ self, ... }:
{
  flake.modules.nixos.ersatztv =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      package = pkgs.ersatztv-next;
      json = pkgs.formats.json { };

      stateDir = "/var/lib/ersatztv";
      address = "127.0.0.1";
      port = 8409;
      upstream = "http://${address}:${toString port}";
      tvgId = "ersatztv.1";
      showsSecret = "services/ersatztv/comedy-shows";

      scheduler = pkgs.writers.writePython3Bin "ersatztv-scheduler" {
        flakeIgnore = [ "E501" ];
      } (builtins.readFile ./scheduler.py);

      channel = json.generate "ersatztv-channel.json" {
        version = "https://ersatztv.org/channel/version/0.1.3";
        playout.folder = "${stateDir}/playout/1";
        ffmpeg = { };
        normalization = {
          audio = {
            mode = "transcode";
            format = "aac";
            bitrate_kbps = 192;
            buffer_kbps = 384;
            channels = 2;
            sample_rate_hz = 48000;
            normalize_loudness = true;
          };
          video = {
            mode = "transcode";
            format = "h264";
            bit_depth = 8;
            width = 1920;
            height = 1080;
            bitrate_kbps = 4000;
            buffer_kbps = 8000;
          };
        };
      };

      lineup = json.generate "ersatztv-lineup.json" {
        version = "https://ersatztv.org/lineup/version/0.0.1";
        server = {
          bind_address = address;
          inherit port;
        };
        output.folder = "/var/cache/ersatztv";
        xmltv.folder = "${stateDir}/xmltv";
        channels = [
          {
            number = "1";
            name = "Shrimp House Comedy";
            config = "${channel}";
            tvg_id = tvgId;
            group = "ErsatzTV";
          }
        ];
      };

      serviceConfig = {
        User = "ersatztv";
        Group = "ersatztv";
        StateDirectory = "ersatztv";
        UMask = "0027";
      };

      schedulerConfig = serviceConfig // {
        Type = "oneshot";
        LoadCredential = "shows:${config.sops.secrets.${showsSecret}.path}";
      };

      schedulerArgs = [
        (lib.getExe scheduler)
        "--shows"
        "%d/shows"
        "--root"
        (lib.head config.nixflix.sonarr.mediaDirs)
        "--playout"
        "${stateDir}/playout/1"
        "--xmltv"
        "${stateDir}/xmltv/${tvgId}.xml"
        "--channel"
        tvgId
        "--cache"
        "${stateDir}/durations.json"
        "--ffprobe"
        "${pkgs.ffmpeg}/bin/ffprobe"
        "--audio-language"
        "ger"
        "--audio-language"
        "deu"
        "--audio-language"
        "eng"
      ];
    in
    {
      imports = [ self.modules.nixos.nixflix ];

      users = {
        users.ersatztv = {
          isSystemUser = true;
          group = "ersatztv";
          extraGroups = [ config.nixflix.globals.libraryOwner.group ];
        };
        groups.ersatztv = { };
      };

      sops.secrets.${showsSecret}.restartUnits = [ "ersatztv-playout.service" ];

      systemd = {
        services = {
          ersatztv = {
            description = "ErsatzTV live channels";
            wantedBy = [ "multi-user.target" ];
            wants = [ "ersatztv-playout.service" ];
            after = [
              "network.target"
              "ersatztv-playout.service"
            ];
            serviceConfig = serviceConfig // {
              ExecStart = "${lib.getExe package} ${lineup}";
              CacheDirectory = "ersatztv";
              Restart = "on-failure";
            };
          };

          ersatztv-playout = {
            description = "Schedule ErsatzTV channel playouts";
            serviceConfig = schedulerConfig // {
              ExecStart = lib.escapeShellArgs schedulerArgs;
            };
          };

          ersatztv-rebuild = {
            description = "Rebuild ErsatzTV channel playouts from scratch";
            serviceConfig = schedulerConfig // {
              ExecStart = lib.escapeShellArgs (schedulerArgs ++ [ "--rebuild" ]);
              ExecStartPost = "+${config.systemd.package}/bin/systemctl try-restart ersatztv.service";
            };
          };

          jellyfin-livetv = {
            wants = [ "ersatztv.service" ];
            after = [ "ersatztv.service" ];
          };
        };

        timers.ersatztv-playout = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "00/6:00";
            Persistent = true;
          };
        };
      };

      nixflix.jellyfin.liveTv = {
        tuners.ersatztv = {
          url = "${upstream}/channels.m3u";
          friendlyName = "ErsatzTV";
        };
        listingProviders.ersatztv = {
          path = "${upstream}/xmltv.xml";
          tuners = [ "ersatztv" ];
        };
      };
    };
}
