{
  perSystem =
    { config, pkgs, ... }:
    {
      devShells.default = pkgs.mkShellNoCC {
        inputsFrom = [ config.pre-commit.devShell ];
        packages = with pkgs; [
          age
          home-manager
          just
          nix-diff
          nix-output-monitor
          nix-tree
          sbctl
          sops
          ssh-to-age
        ];
        shellHook = ''
          export SOPS_AGE_KEY_FILE="$(git rev-parse --show-toplevel)/secrets/yubikeys.txt"
        '';
      };
    };
}
