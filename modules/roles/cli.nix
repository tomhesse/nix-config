{ self, ... }:
{
  flake.modules.homeManager.cli = {
    imports = [
      self.modules.homeManager.base
      self.modules.homeManager.delta
      self.modules.homeManager.direnv
      self.modules.homeManager.gh
      self.modules.homeManager.gh-dash
      self.modules.homeManager.git
      self.modules.homeManager.lazygit
      self.modules.homeManager.nix-index
      self.modules.homeManager.starship
      self.modules.homeManager.yazi
      self.modules.homeManager.zoxide
    ];
  };
}
