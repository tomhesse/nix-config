{ inputs, ... }:
{
  flake-file.inputs.nix-index-database = {
    url = "github:nix-community/nix-index-database";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.homeManager.nix-index =
    { config, ... }:
    {
      imports = [ inputs.nix-index-database.homeModules.nix-index ];

      programs.nix-index-database.comma.enable = true;

      home.persistence."/persistent".directories = [
        "${config.xdg.relativeStateHome}/comma"
      ];
    };
}
