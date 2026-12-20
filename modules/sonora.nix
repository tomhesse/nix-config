{ inputs, self, ... }:
{
  flake-file.inputs.sonora.url = "github:sonorahq/sonora/stable";

  flake.modules.nixos.sonora = {
    nix.settings = {
      extra-substituters = [ "https://sonora.cachix.org" ];
      extra-trusted-public-keys = [
        "sonora.cachix.org-1:qbPeDsvZPbwUWHpQS5Oe0bjz5oHAVscHem+MCzwrc9Q="
      ];
    };
  };

  flake.modules.homeManager.sonora =
    { config, ... }:
    {
      imports = [
        inputs.sonora.homeModules.default
        self.modules.homeManager.sops
      ];

      programs.sonora = {
        enable = true;
        settings = {
          appearance.theme = "catppuccin/${config.catppuccin.flavor}";
          discord.presence = true;
          playback.skip_ai_music = true;
          scrobbling.skip_providers = [ "spotify" ];
        };
      };

      programs.umbriel.settings = {
        scratchpad = [
          {
            name = "music";
            spawn_when_empty = "${config.home.profileDirectory}/bin/sonora";
            hide_when_empty = true;
            proportional_size = true;
          }
        ];
        window_rule = [
          {
            match.app_id = "^sonora$";
            default_scratchpad = "music";
            default_focused = true;
          }
        ];
        keybinds."Mod+S" = "scratchpad-toggle music";
      };

      sops.secrets."services/spotify/soloist-key".path =
        "${config.xdg.dataHome}/sonora/accounts/spotify/soloist/key";

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeConfigHome}/sonora"
        "${config.xdg.relativeDataHome}/sonora"
      ];
    };
}
