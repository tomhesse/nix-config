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
            # TODO: bring lastgenre back once nixpkgs ships beets >= 2.15.0. Last.fm only serves
            # tags to keys owned by Pro accounts, and 2.15.0 lets lastgenre read a personal
            # lastfm.api_key (beetbox/beets#7176); keep the key quoted in YAML.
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
