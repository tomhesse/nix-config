{ inputs, self, ... }:
{
  flake-file.inputs.luciole.url = "github:noctalia-dev/luciole/cachix";

  flake.modules.nixos.luciole = {
    imports = [
      inputs.luciole.nixosModules.default
      self.modules.nixos.noctalia-cache
    ];

    programs.luciole.enable = true;

    services.gvfs.enable = true;
  };

  flake.modules.homeManager.luciole =
    { config, ... }:
    {
      imports = [
        inputs.luciole.homeModules.default
        self.modules.homeManager.noctalia
      ];

      programs.luciole.enable = true;

      xdg.mimeApps = {
        enable = true;
        defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";
      };

      programs.noctalia.settings.theme.templates = {
        enable_builtin_templates = true;
        builtin_ids = [ "luciole" ];
      };

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeStateHome}/luciole"
      ];
    };
}
