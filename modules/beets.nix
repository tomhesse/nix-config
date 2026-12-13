{
  flake.modules.homeManager.beets =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      fishEnabled = config.programs.fish.enable;
      mpdEnabled = config.services.mpd.enable;
    in
    {
      home.persistence."/persistent" = {
        files = [
          "${config.xdg.relativeDataHome}/beets/musiclibrary.db"
        ]
        ++ lib.optional fishEnabled "${config.xdg.relativeConfigHome}/fish/completions/beet.fish";
      };

      programs.beets = {
        enable = true;
        package = pkgs.python3.pkgs.beets.override {
          pluginOverrides = {
            autobpm.enable = true;
            badfiles.enable = true;
            convert.enable = true;
            fetchart.enable = true;
            info.enable = true;
            inline.enable = true;
            lastgenre.enable = true;
            musicbrainz.enable = true;
            replaygain.enable = true;
          }
          // lib.optionalAttrs mpdEnabled { mpdupdate.enable = true; }
          // lib.optionalAttrs fishEnabled { fish.enable = true; };
        };
        settings = {
          library = "${config.xdg.dataHome}/beets/musiclibrary.db";
          directory = "/mnt/music";
          plugins = [
            "autobpm"
            "badfiles"
            "convert"
            "fetchart"
            "info"
            "inline"
            "lastgenre"
            "musicbrainz"
            "replaygain"
          ]
          ++ lib.optional mpdEnabled "mpdupdate"
          ++ lib.optional fishEnabled "fish";
          per_disc_numbering = true;
          ui.color = true;
          import = {
            move = true;
            bell = true;
            timid = true;
          };
          match = {
            ignored_media = [
              "Data CD"
              "DVD"
              "DVD-Video"
              "Blu-ray"
              "HD-DVD"
              "VCD"
              "SVCD"
              "UMD"
              "VHS"
            ];
            preferred = {
              countries = [
                "DE"
                "XE"
                "XW"
              ];
              media = [
                "CD"
                "Digital Media|File"
              ];
            };
          };
          paths = {
            default = "%if{$albumartists,%first{$albumartists},$albumartist}/$year - $album%aunique{}/%if{$multidisc,Disc $disc/}$track - $title";
            singleton = "Non-Album/$artist/$title";
            comp = "Compilations/$year - $album%aunique{}/$track - $artist - $title";
          };
          item_fields.multidisc = "1 if disctotal > 1 else 0";
          convert.dest = "${config.xdg.userDirs.extraConfig.TEMP}/MP3s";
          fetchart = {
            cautious = true;
            enforce_ratio = "2%";
            minwidth = 500;
            sources = [
              "filesystem"
              { coverart = "release"; }
              "itunes"
              { coverart = "releasegroup"; }
              "amazon"
              "albumart"
            ];
          };
          replaygain.backend = "ffmpeg";
        };
      };
    };
}
