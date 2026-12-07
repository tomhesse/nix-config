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
    { osConfig, ... }:
    {
      imports = [ inputs.umbriel.homeModules.default ];

      programs.umbriel = {
        enable = true;
        package = null;
        settings = {
          include.files = [ "${osConfig.programs.umbriel.package}/share/umbriel/config.toml" ];
          input.keyboard.layout = "eu";
        };
      };
    };
}
