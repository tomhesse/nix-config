# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A NixOS + home-manager flake for five machines, built with the **dendritic pattern**:
every file under `modules/` is a flake-parts module, auto-imported by `import-tree`.
There is no central module list — adding a file to `modules/` is enough to load it.

Hosts: `loki` (Framework 13 laptop), `tyr` (desktop), `mimir` (home server),
`installer` (ISO), `fenrir` (home-manager only, on Ubuntu/WSL).

## Commands

Everything needs the dev shell (`direnv` loads it automatically; otherwise `nix develop`).

```bash
pre-commit run --all-files          # format + lint (nixfmt, deadnix, statix, typos, shellcheck, ripsecrets, …)
nix fmt                             # nixfmt-tree only
nix run .#write-flake               # regenerate flake.nix after changing any flake-file.inputs
nix build .#checks.x86_64-linux.pre-commit .#checks.x86_64-linux.check-flake-file

# Evaluate configurations without building them (a quick local check; CI builds them)
nix eval --json .#nixosConfigurations --apply 'cs: builtins.mapAttrs (_: c: c.config.system.build.toplevel.drvPath) cs'
nix eval --json .#homeConfigurations --apply 'cs: builtins.mapAttrs (_: c: c.activationPackage.drvPath) cs'

# Build a single host
nix build .#checks.x86_64-linux."configurations/nixos/loki"
nix build .#installer-iso

# Apply a configuration
nixos-rebuild switch --flake . --sudo       # local host
nixos-rebuild switch --flake .#<host> --build-host <user@target> \
  --target-host <user@target> --ask-sudo-password    # remote host, built there

just --list                                 # deployment/key recipes (see README.md)
```

`nix flake check` builds every host and is rarely what you want; prefer the `nix eval`
commands or a single-host build.

## Architecture

### Layout

`modules/` is grouped by area. The directories exist for people only: `import-tree`
loads every file wherever it lives, and a module's name (`flake.modules.<class>.<name>`)
does not depend on its path, so moving a file changes nothing that imports it.

- `roles/` — the role import lists (see below)
- `system/` — OS plumbing: `boot/`, `storage/`, `backups/`, `alerting/`, `networking/`,
  `impermanence/`, `sops/`, plus nix, nixpkgs and other host-wide basics
- `services/` — server applications (nginx, authelia, nixflix, immich, …)
- `desktop/` — the graphical session (noctalia, umbriel, pipewire, xdg, …)
- `apps/` — desktop applications, with `games/` and `music/`
- `cli/` — shell tools, with `git/` and `shells/`
- `theme/`, `users/`, `hosts/`, `flake/` — theming, user accounts, hosts, flake plumbing

Encrypted secrets live outside `modules/`, in the root `secrets/` directory.

### Module classes

Each file declares modules under `flake.modules.<class>.<name>`, where class is
`nixos` or `homeManager`. They are consumed elsewhere as `self.modules.nixos.<name>` /
`self.modules.homeManager.<name>`. A single file commonly defines both classes for the
same concern (see `modules/system/sops/default.nix`, `modules/system/home-manager.nix`) —
keep the NixOS and home-manager halves of a feature in one file.

### Module ownership

The module is the unit of a **feature**, not of a program: configuration that exists
because of a feature lives in that feature's module, even when it sets options owned by
another program. `delta.nix` sets the pager for gh, gh-dash and lazygit;
`modules/apps/claude/default.nix` sets the VS Code extension and its settings. Ask "why
does this line exist?", not "whose option is this?" — the test is whether the foreign
lines should disappear when the module is deleted.

Corollaries:

- **The owner never mentions its guests.** `vscodium.nix` knows nothing about Claude,
  `git.nix` nothing about delta, `msmtp.nix` nothing about restic.
- **A shared mechanism is used, it does not reach in.** `notify-failure` and the unfree
  allowlist expose something others opt into
  (`onFailure = [ "notify-failure@%N.service" ]`, `allowedUnfree = [ "steam" ]`). The mechanism never lists its users, so it has to
  expose a mergeable option or attribute. Ask who decides: delta decides gh's pager;
  restic decides it wants alerts.
- **Host files stay thin.** A host sets what is specific to the machine (hostname,
  monitors, disks, what it backs up and where). Wiring that holds for every host running a
  feature belongs in the feature. Backup targets count as host data: a host declares its
  `restic.<location>.repos` even where another host declares the same ones.
- **Reading is fine.** Reading another module's config is not a violation; only setting
  its options for reasons it does not own.

### Dependency imports

A module imports what it references by name and cannot run without: `restic`, `sanoid`,
`syncoid` and `auto-upgrade` import `self.modules.nixos.notify-failure`, which in turn
imports `nixos.msmtp`; `zfs` and `smartd` import `nixos.msmtp` for their own alerts;
`vscodium` imports `homeManager.gnome-keyring`. Settings merged into another module's
options are not imports.

This only works because `modules/flake/modules.nix` gives every `flake.modules.*` a
module-system `key`, so repeated imports deduplicate instead of declaring the same
options twice. It is a local replacement for flake-parts' `flakeModules.modules`, which
leaves the key unset (an open TODO upstream) — do not import both, and do not drop
the key.

### Role aggregation

Modules compose into roles, which hosts import:

```
base ← desktop ← (loki, tyr)
base ← server  ← mimir
base ← wsl     ← fenrir (homeManager only)
```

`modules/roles/` holds `base.nix`, `cli.nix`, `desktop.nix`, `server.nix` and `wsl.nix`, which are
pure import lists. Put a new feature module in its own file, then add it to the right
role — hosts should only import roles plus host-specific modules. A NixOS role brings in
its home-manager half itself through `home-manager.sharedModules`, so a host importing
`nixos.desktop` gets `homeManager.desktop` too. `sharedModules` only reaches users that
exist in `home-manager.users`, which is why `user-thesse` declares
`home-manager.users.thesse`.

### Hosts

`modules/hosts/<host>/default.nix` sets `configurations.nixos.<host>.module` (or
`configurations.home-manager.<host>.module` for `fenrir`). Those options are defined in
`modules/flake/configurations/`, which turn them into `nixosConfigurations` /
`homeConfigurations` and register per-host `checks`. A host file holds only: role
imports, host-specific module imports, `home-manager.users.<user>.imports` for
host-specific home-manager features (tyr's games and music tools),
`hardware.facter.reportPath`, hostname, timezone, `system.stateVersion`.

Hardware is declared via `nixos-facter` (`facter.json`, regenerated by `just deploy`),
not `hardware-configuration.nix`. Disk layout lives in
`flake.diskoConfigurations.<host>` in `modules/hosts/<host>/disko.nix` and is imported
by the host as `self.diskoConfigurations.<host>`.

### Flake inputs

`flake.nix` is **generated** — never edit it. Each module declares the inputs it needs
inline via `flake-file.inputs.<name>`, colocated with the module that uses it (e.g.
`modules/system/sops/default.nix` declares `sops-nix`). After changing those, run
`nix run .#write-flake`; CI fails on drift via the `check-flake-file` check.

`nixpkgs` is the `nixos-26.11` release.

### Unfree packages

There is no global `allowUnfree`. A module that needs an unfree package adds the
package name to the flake-level `allowedUnfree` list at the top of its own file
(`modules/apps/obsidian.nix`, `modules/apps/games/steam.nix`);
`modules/system/nixpkgs.nix` turns that list into `allowUnfreePredicate`.

### CI and binary cache

CI (`.github/workflows/check.yml`) runs the hooks and the flake-file check, then builds
every NixOS and home-manager configuration. Builds pull from and push to the public
Cachix cache `tomhesse`, which every NixOS host also uses as a substituter
(`modules/system/cachix.nix`).

The push goes through the `push-cache` package, which leaves out every package in
`allowedUnfree` and everything that depends on one: several of them may not be
redistributed. A new unfree package is therefore excluded from the public cache just by
being added to `allowedUnfree`.

### Secrets

sops-nix with post-quantum age keys only: two YubiKeys (hybrid ML-KEM via
age-plugin-yubikey, stubs in `secrets/yubikeys.txt`, which the dev shell sets as
`SOPS_AGE_KEY_FILE`) for the human, an `age-keygen -pq` key per host at
`/var/lib/sops-nix/key.txt` (under `/persistent` on impermanent hosts), and a user key
for home-manager. The `sops-recipients` hook rejects any other recipient. sops shows no
prompt when a YubiKey waits for a touch; "Failed to decrypt YubiKey stanza" usually
means it was not touched. Three scopes, each with its own rule in `.sops.yaml`:

- `secrets/hosts/<host>/nixos.yaml` — host-specific, the default sops file
- `secrets/nixos.yaml` — shared across all hosts, referenced with
  `sopsFile = config.sops.sharedSecretsFile`
- `secrets/thesse.yaml` — user secrets (home-manager)

Only `modules/system/sops/default.nix` knows these paths. After editing `.sops.yaml`,
run `just sops-rekey`.

### Impermanence

`loki` and `tyr` have an ephemeral btrfs root: the initrd rotates `@` into
`@old_roots/<timestamp>` on every boot (`modules/system/impermanence/default.nix`), so
anything not declared in `environment.persistence."/persistent"` or
`home.persistence."/persistent"` is lost. A new module that stores state must declare its
paths. Helpers on those hosts: `persist-cleanup --dry-run` (finds undeclared paths in the
store) and `btrfs-diff`. A host with a persistent root does not import
`self.modules.nixos.impermanence`.

## Conventions

- Shared cross-host settings (monitor layout, unfree lists, persistence) go through
  custom flake-level or NixOS options rather than being repeated — see
  `modules/desktop/monitors.nix`, `modules/system/nixpkgs.nix`.
- Site facts (domain, admin address, mail relay) live in the flake-level
  `homelab` option (`modules/system/homelab.nix`) and are read from the outer flake-parts
  `config`, never written out again. It holds facts only, no service wiring.
- `.pre-commit-config.yaml` is a store symlink; change hooks in
  `modules/flake/git-hooks.nix`.
- Claude Code's own settings for this machine are declared in
  `modules/apps/claude/default.nix` (home-manager), not in `.claude/settings.json`.
- Commits are conventional with a module-name scope: `feat(claude): …`,
  `fix(networkmanager): …`, `chore(restic): …`. Scope matches the module file name
  (the directory name for a `default.nix`, the host name for files under `hosts/`),
  never the directory it sits in.
