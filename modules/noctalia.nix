{ inputs, self, ... }:
{
  flake-file.inputs.noctalia.url = "github:noctalia-dev/noctalia/cachix";

  flake.modules.nixos.noctalia =
    { lib, ... }:
    {
      imports = [
        inputs.noctalia.nixosModules.default
        self.modules.nixos.noctalia-cache
      ];

      programs.noctalia = {
        enable = true;
        recommendedServices.enable = true;
        systemd = {
          enable = true;
          target = "umbriel-session.target";
        };
      };

      # umbriel-session.target starts after graphical-session.target, so the
      # upstream Before=graphical-session.target forms an ordering cycle
      systemd.user.services.noctalia.before = lib.mkForce [ ];
    };

  flake.modules.homeManager.noctalia =
    { config, ... }:
    {
      imports = [
        inputs.noctalia.homeModules.default
        self.modules.homeManager.wallpaper
      ];

      programs.noctalia = {
        enable = true;
        settings = {
          shell.launch_apps_as_systemd_services = true;
          wallpaper.default.path = "${config.wallpaper}";
        };
      };

      systemd.user.tmpfiles.rules = [ "r %S/noctalia/settings.toml" ];

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeStateHome}/noctalia"
      ];
    };
}
