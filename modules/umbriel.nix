{ inputs, self, ... }:
{
  flake-file.inputs.umbriel.url = "github:noctalia-dev/umbriel/cachix";

  flake.modules.nixos.umbriel = {
    imports = [
      inputs.umbriel.nixosModules.default
      self.modules.nixos.noctalia-cache
    ];

    programs.umbriel.enable = true;
  };

  flake.modules.homeManager.umbriel =
    {
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      inherit (lib)
        concatMap
        filterAttrs
        getExe
        listToAttrs
        mkIf
        mod
        nameValuePair
        range
        ;

      kitty = getExe pkgs.kitty;
      umbriel = getExe osConfig.programs.umbriel.package;
      noctalia = getExe osConfig.programs.noctalia.package;

      locked = action: {
        action = "spawn ${noctalia} msg ${action}";
        allow_when_locked = true;
      };

      workspaceBinds = listToAttrs (
        concatMap (
          i:
          let
            key = toString (mod i 10);
          in
          [
            (nameValuePair "Mod+${key}" "workspace-switch --index ${toString i}")
            (nameValuePair "Mod+Shift+${key}" "window-move-to-workspace --index ${toString i}")
            (nameValuePair "Mod+Ctrl+${key}" "workspace-swap --index ${toString i}")
          ]
        ) (range 1 10)
      );

      outputs = lib.mapAttrs' (_: m: {
        name = m.identifier;
        value = {
          mode = "${m.resolution}@${toString m.refreshRate}";
          position = [
            m.position.x
            m.position.y
          ];
          scale = 1.0 * m.scale;
          transform = m.rotation;
          vrr = "fullscreen";
          focus_at_startup = m.primary;
        };
      }) osConfig.monitors;

      internal = lib.attrNames (filterAttrs (_: m: m.internal) osConfig.monitors);
      panel = lib.head internal;
    in
    {
      imports = [
        inputs.umbriel.homeModules.default
        self.modules.homeManager.noctalia
      ];

      programs.noctalia.settings.theme.templates = {
        enable_builtin_templates = true;
        builtin_ids = [ "umbriel" ];
      };

      programs.umbriel = {
        enable = true;
        package = null;
        settings = {
          include.optional.files = [ "noctalia.toml" ];
          general.show_cheatsheet = false;
          input.keyboard.layout = "eu";
          output = outputs;
          events = mkIf (internal != [ ]) {
            lid_close = "${umbriel} msg output-disable ${panel}";
            lid_open = "${umbriel} msg output-enable ${panel}";
          };

          scratchpad = [ { name = "main"; } ];

          window_rule = [
            {
              match.app_id = "^dev.noctalia.Noctalia$";
              default_floating = true;
              default_floating_size_px = {
                width = 1020;
                height = 900;
              };
            }
            {
              match.app_id = "^dev.noctalia.UmbrielSharePicker$";
              default_floating = true;
              default_floating_size_px = {
                width = 800;
                height = 600;
              };
            }
            {
              match.app_id = "^dev.noctalia.UmbrielShortcuts$";
              default_floating = true;
              default_floating_size_px = {
                width = 940;
                height = 640;
              };
            }
            {
              match.app_id = "^org\\.gnupg\\.pinentry-qt$";
              default_pinned = true;
              default_focused = true;
            }
            {
              match.title = "^(Picture-in-Picture|Picture in picture)$";
              default_floating = true;
              default_maximize = false;
              default_position = {
                x = 20;
                y = 20;
                anchor = "bottom_right";
              };
            }
            {
              match.title = "^notificationtoasts_.+_desktop";
              default_position = {
                x = 0;
                y = 0;
                anchor = "bottom_right";
              };
              default_focused = false;
              default_pinned = true;
            }
          ];
          keybinds = {
            "Mod+Shift+Slash" = "cheatsheet-toggle";

            "Mod+Return" = {
              action = "spawn ${kitty}";
              repeat = false;
            };
            "Mod" = "spawn ${noctalia} msg panel-toggle launcher";
            "Mod+V" = "spawn ${noctalia} msg panel-toggle clipboard";
            "Mod+N" = "spawn ${noctalia} msg panel-toggle control-center notifications";

            "Mod+Q" = {
              action = "window-close";
              repeat = false;
            };
            "Mod+F" = {
              action = "window-toggle-fullscreen";
              repeat = false;
            };
            "Mod+Shift+F" = {
              action = "window-toggle-maximize";
              repeat = false;
            };
            "Mod+M" = {
              action = "window-toggle-maximize-to-edges";
              repeat = false;
            };
            "Mod+Alt+F" = {
              action = "window-toggle-windowed-fullscreen";
              repeat = false;
            };
            "Mod+T" = {
              action = "window-toggle-floating";
              repeat = false;
            };
            "Mod+Shift+T" = {
              action = "window-focus-switch-floating";
              repeat = false;
            };
            "Mod+P" = {
              action = "window-toggle-pinned";
              repeat = false;
            };
            "Mod+W" = {
              action = "column-toggle-tabbed";
              repeat = false;
            };
            "Mod+C" = "column-center";
            "Mod+R" = "window-cycle-primary-extent";
            "Mod+Shift+R" = "window-cycle-secondary-extent";
            "Mod+Minus" = "window-modify-primary-extent -0.1";
            "Mod+Equal" = "window-modify-primary-extent +0.1";
            "Mod+Shift+Minus" = "window-modify-secondary-extent -0.1";
            "Mod+Shift+Equal" = "window-modify-secondary-extent +0.1";
            "Mod+Comma" = "window-consume-or-expel-left";
            "Mod+Period" = "window-consume-or-expel-right";
            "Mod+Ctrl+Comma" = "window-consume-from-left";
            "Mod+Ctrl+Period" = "window-consume-from-right";

            "Mod+H" = "window-focus-left";
            "Mod+L" = "window-focus-right";
            "Mod+J" = "window-focus-or-workspace-down";
            "Mod+K" = "window-focus-or-workspace-up";
            "Mod+F1" = "window-focus-next";
            "Mod+Alt+H" = "column-focus-tab-previous";
            "Mod+Alt+L" = "column-focus-tab-next";
            "Mod+WheelUp" = "window-focus-left";
            "Mod+WheelDown" = "window-focus-right";
            "Mod+Ctrl+WheelUp" = "zoom-in";
            "Mod+Ctrl+WheelDown" = "zoom-out";
            "Mod+Home" = "column-focus-first";
            "Mod+End" = "column-focus-last";

            "Mod+Shift+H" = "column-move-left";
            "Mod+Shift+J" = "window-move-or-workspace-down";
            "Mod+Shift+K" = "window-move-or-workspace-up";
            "Mod+Shift+L" = "column-move-right";
            "Mod+Shift+Home" = "column-move-to-first";
            "Mod+Shift+End" = "column-move-to-last";

            "Mod+Ctrl+H" = "output-focus-left";
            "Mod+Ctrl+J" = "output-focus-down";
            "Mod+Ctrl+K" = "output-focus-up";
            "Mod+Ctrl+L" = "output-focus-right";
            "Mod+Ctrl+Shift+H" = "column-move-to-output-left";
            "Mod+Ctrl+Shift+J" = "column-move-to-output-down";
            "Mod+Ctrl+Shift+K" = "column-move-to-output-up";
            "Mod+Ctrl+Shift+L" = "column-move-to-output-right";

            "Mod+O" = {
              action = "overview-toggle";
              repeat = false;
            };
            "Mod+U" = "workspace-next";
            "Mod+I" = "workspace-previous";
            "Mod+Shift+U" = "window-move-to-workspace-next";
            "Mod+Shift+I" = "window-move-to-workspace-previous";
            "Mod+Ctrl+U" = "workspace-move-down";
            "Mod+Ctrl+I" = "workspace-move-up";

            "Mod+Shift+Space" = {
              action = "window-move-to-scratchpad main";
              repeat = false;
            };
            "Mod+Space" = "scratchpad-toggle main";
            "Mod+Ctrl+Space" = {
              action = "window-restore-from-scratchpad main";
              repeat = false;
            };
            "Mod+Tab" = "scratchpad-focus-next main";

            "Print" = "spawn ${noctalia} msg screenshot-region";
            "Ctrl+Print" = "spawn ${noctalia} msg screenshot-fullscreen";
            "Alt+Print" = "spawn ${noctalia} msg screenshot-window";

            "Mod+Shift+E" = "spawn ${noctalia} msg panel-toggle session";

            "XF86AudioMute" = locked "volume-mute";
            "XF86AudioRaiseVolume" = locked "volume-up";
            "XF86AudioLowerVolume" = locked "volume-down";
            "XF86MonBrightnessUp" = locked "brightness-up";
            "XF86MonBrightnessDown" = locked "brightness-down";
            "XF86AudioPlay" = locked "media toggle";
            "XF86AudioStop" = locked "media stop";
            "XF86AudioPrev" = locked "media previous";
            "XF86AudioNext" = locked "media next";
          }
          // workspaceBinds;
        };
      };
    };
}
