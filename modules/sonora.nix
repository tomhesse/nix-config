{ inputs, ... }:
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
      imports = [ inputs.sonora.homeModules.default ];

      programs.sonora = {
        enable = true;
        settings.appearance.theme = "catppuccin/${config.catppuccin.flavor}";
      };

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeConfigHome}/sonora"
        "${config.xdg.relativeDataHome}/sonora"
      ];
    };
}
