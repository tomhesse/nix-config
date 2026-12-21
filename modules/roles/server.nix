{ self, ... }:
{
  flake.modules.nixos.server = {
    imports = [
      self.modules.nixos.base
      self.modules.nixos.lts-kernel
      self.modules.nixos.msmtp
      self.modules.nixos.networkd
    ];

    home-manager.sharedModules = [ self.modules.homeManager.server ];
  };

  flake.modules.homeManager.server = {
    imports = [
      self.modules.homeManager.base
    ];
  };
}
