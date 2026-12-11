{ self, ... }:
{
  configurations.nixos.mimir.module =
    { lib, pkgs, ... }:
    {
      imports = [
        self.diskoConfigurations.mimir
        self.modules.nixos.authelia
        self.modules.nixos.auto-upgrade
        self.modules.nixos.common-cpu-intel
        self.modules.nixos.common-pc-ssd
        self.modules.nixos.grub
        self.modules.nixos.immich
        self.modules.nixos.lldap
        self.modules.nixos.nixflix
        self.modules.nixos.nginx
        self.modules.nixos.paperless
        self.modules.nixos.server
        self.modules.nixos.smartd
        self.modules.nixos.user-thesse
        self.modules.nixos.zfs
      ];

      users.users.thesse.shell = lib.mkForce pkgs.bash;

      home-manager.users.thesse.imports = [
        self.modules.homeManager.server
      ];

      hardware.facter.reportPath = ./facter.json;

      networking.hostName = "mimir";

      system.stateVersion = "26.11";

      time.timeZone = "Europe/Berlin";
    };
}
