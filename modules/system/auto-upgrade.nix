{ self, ... }:
{
  flake.modules.nixos.auto-upgrade = {
    imports = [ self.modules.nixos.notify-failure ];

    # The flake URI carries no fragment: nixos-rebuild resolves
    # nixosConfigurations.<hostname> on its own, so this stays host-agnostic.
    system.autoUpgrade = {
      enable = true;
      flake = "github:tomhesse/nix-config";
      operation = "switch";

      # --upgrade only updates channels, which are disabled here, so for a
      # flake system it does nothing but log two warnings per run.
      upgrade = false;

      dates = "00:00";
      randomizedDelaySec = "15m";
      fixedRandomDelay = true;

      # The window is a check after the build, not a wait: finishing before
      # lower skips the reboot just like finishing after upper, so dates sits on
      # the lower edge and the window spans the build-time variance. 00:00-01:00
      # ends before postgresqlBackup (01:15), which starts the nightly chain of
      # restic backups that a reboot would cut off.
      allowReboot = true;
      rebootWindow = {
        lower = "00:00";
        upper = "01:00";
      };
    };

    systemd.services.nixos-upgrade.onFailure = [ "notify-failure@%N.service" ];
  };
}
