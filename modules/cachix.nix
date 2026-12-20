{ config, lib, ... }:
let
  cache = "tomhesse";

  unfree = lib.concatMapStringsSep "|" lib.escapeRegex config.allowedUnfree;
in
{
  flake.modules.nixos.cachix = {
    nix.settings = {
      extra-substituters = [ "https://${cache}.cachix.org" ];
      extra-trusted-public-keys = [
        "${cache}.cachix.org-1:fz/09qRbdw4RxGeY3JbJNvcSWb2ibLEH0DLyk6iwF2k="
      ];
    };
  };

  perSystem =
    { pkgs, ... }:
    {
      packages.push-cache = pkgs.writeShellApplication {
        name = "push-cache";

        runtimeInputs = with pkgs; [
          cachix
          coreutils
          findutils
          gnugrep
          nix
        ];

        text = ''
          dry_run=false
          if [ "''${1:-}" = "--dry-run" ]; then
            dry_run=true
            shift
          fi

          tmp=$(mktemp -d)
          trap 'rm -rf "$tmp"' EXIT

          nix-store --query --requisites "$@" | sort -u > "$tmp/closure"
          grep -E '^/nix/store/[a-z0-9]{32}-(${unfree})-[0-9]' "$tmp/closure" > "$tmp/unfree" || true
          xargs -r nix-store --query --referrers-closure < "$tmp/unfree" | sort -u > "$tmp/blocked"
          comm -23 "$tmp/closure" "$tmp/blocked" > "$tmp/push"

          echo "Skipping $(($(wc -l < "$tmp/closure") - $(wc -l < "$tmp/push"))) paths that are or depend on unfree packages" >&2
          if "$dry_run"; then
            cat "$tmp/push"
          else
            cachix push ${cache} < "$tmp/push"
          fi
        '';
      };
    };
}
