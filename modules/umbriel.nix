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
    { lib, osConfig, ... }:
    let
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
          focus_at_startup = m.primary;
        };
      }) osConfig.monitors;
    in
    {
      imports = [ inputs.umbriel.homeModules.default ];

      programs.umbriel = {
        enable = true;
        package = null;
        settings = {
          include.files = [ "${osConfig.programs.umbriel.package}/share/umbriel/config.toml" ];
          input.keyboard.layout = "eu";
          output = outputs;
          keybinds = {
            "Mod+J" = "window-focus-or-workspace-down";
            "Mod+K" = "window-focus-or-workspace-up";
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

            "Mod+U" = "workspace-next";
            "Mod+I" = "workspace-previous";
            "Mod+Shift+U" = "column-move-to-workspace-next";
            "Mod+Shift+I" = "column-move-to-workspace-previous";
            "Mod+Ctrl+U" = "workspace-move-down";
            "Mod+Ctrl+I" = "workspace-move-up";
          };
        };
      };
    };
}
