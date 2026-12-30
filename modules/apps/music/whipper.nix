{
  flake.modules.homeManager.whipper =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.whipper;
    in
    {
      options.whipper.drive = {
        vendor = lib.mkOption {
          type = lib.types.str;
          description = "Vendor of the optical drive, as `whipper drive list` reports it.";
        };

        model = lib.mkOption {
          type = lib.types.str;
          description = "Model of the optical drive, as `whipper drive list` reports it.";
        };

        release = lib.mkOption {
          type = lib.types.str;
          description = "Firmware release of the optical drive, as `whipper drive list` reports it.";
        };

        readOffset = lib.mkOption {
          type = lib.types.int;
          description = "Sample read offset of the drive, from `whipper offset find`.";
        };

        defeatsCache = lib.mkOption {
          type = lib.types.bool;
          description = "Whether the drive's audio cache can be defeated, from `whipper drive analyze`.";
        };
      };

      config = {
        home.packages = [ pkgs.whipper ];

        xdg.configFile."whipper/whipper.conf".text = lib.generators.toINI { } {
          "drive:${cfg.drive.model}" = {
            inherit (cfg.drive) vendor model release;
            read_offset = cfg.drive.readOffset;
            defeats_cache = if cfg.drive.defeatsCache then "True" else "False";
          };

          "whipper.cd.rip" = {
            prompt = true;
            output_directory = "${config.xdg.userDirs.extraConfig.TEMP}/rips";
            track_template = "%%A - %%d/%%t - %%n";
            disc_template = "%%A - %%d/%%A - %%d";
          };
        };
      };
    };
}
