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
      # upstream After= on it forms a cycle with Before=graphical-session.target;
      # order after the compositor service like the shipped noctalia.service
      systemd.user.services.noctalia.after = lib.mkForce [ "umbriel.service" ];
    };

  flake.modules.homeManager.noctalia =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      kbdBacklight = "${lib.getExe pkgs.brightnessctl} --device='*::kbd_backlight' --quiet";
    in
    {
      imports = [
        inputs.noctalia.homeModules.default
        self.modules.homeManager.wallpaper
      ];

      programs.noctalia = {
        enable = true;
        settings = {
          shell = {
            launch_apps_as_systemd_services = true;
            launcher.layout = "simple";
            screenshot.directory = "${config.xdg.userDirs.pictures}/screenshots";
          };
          bar.default = {
            start = [
              "workspaces"
              "active_window"
            ];
            end = [
              "cpu"
              "ram"
              "volume"
              "brightness"
              "battery"
              "network"
              "bluetooth"
              "notifications"
              "control-center"
              "tray"
              "session"
            ];
          };
          widget.network.show_label = false;
          control_center.calendar.show_week_numbers = true;
          lockscreen.transition = [
            "pixel"
            "honeycomb"
            "stripes"
            "crt"
          ];
          battery.warning_threshold = 20;
          theme.builtin = "Catppuccin";
          wallpaper.default.path = "${config.wallpaper}";

          location = {
            latitude = 53.08;
            longitude = 8.80;
          };

          nightlight = {
            enabled = true;
            temperature_day = 6500;
            temperature_night = 4000;
          };

          idle.behavior = {
            lock = {
              timeout = 300;
              action = "lock";
            };
            screen-off = {
              timeout = 330;
              action = "screen_off";
            };
            keyboard-backlight-off = {
              timeout = 330;
              action = "command";
              command = "${kbdBacklight} --save set 0";
              resume_command = "${kbdBacklight} --restore";
            };
            suspend = {
              timeout = 1800;
              action = "lock_and_suspend";
            };
          };
        };
      };

      systemd.user.tmpfiles.rules = [ "r %S/noctalia/settings.toml" ];

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeStateHome}/noctalia"
      ];
    };
}
