{
  flake.modules.homeManager.nh =
    { config, ... }:
    let
      projects = config.xdg.userDirs.extraConfig.PROJECTS or "${config.home.homeDirectory}/projects";
    in
    {
      programs.nh = {
        enable = true;
        flake = "${projects}/nix/nix-config";
      };
    };
}
