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
        };
      };
    };
}
