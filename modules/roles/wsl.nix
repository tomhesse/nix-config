{ self, ... }:
{
  flake.modules.homeManager.wsl = {
    imports = [
      self.modules.homeManager.base
      self.modules.homeManager.delta
      self.modules.homeManager.direnv
      self.modules.homeManager.git
      self.modules.homeManager.lazygit
      self.modules.homeManager.nh
      self.modules.homeManager.nix-index
      self.modules.homeManager.starship
      self.modules.homeManager.yazi
      self.modules.homeManager.zoxide
    ];
  };
}
