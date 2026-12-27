# List disk IDs on remote target
disk-id target:
    ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no {{target}} -- ls /dev/disk/by-id/

# Create the host and host-secrets directories
init-host host:
    mkdir -p modules/hosts/{{host}} secrets/hosts/{{host}}

# Generate SSH host key for a new host (pass "etc/ssh" for a persistent root)
gen-host-key host dir="persistent/etc/ssh":
    mkdir -p /tmp/extra-files/{{host}}/{{dir}}
    ssh-keygen -t ed25519 -f /tmp/extra-files/{{host}}/{{dir}}/ssh_host_ed25519_key -N "" -C "root@{{host}}"
    cp /tmp/extra-files/{{host}}/{{dir}}/ssh_host_ed25519_key.pub modules/hosts/{{host}}/

# Generate secure boot signing keys
gen-sbctl-keys host:
    mkdir -p /tmp/extra-files/{{host}}/persistent/var/lib/sbctl
    sbctl create-keys --disable-landlock --export /tmp/extra-files/{{host}}/persistent/var/lib/sbctl/keys --database-path /tmp/extra-files/{{host}}/persistent/var/lib/sbctl/GUID

# Generate a post-quantum sops key for a new host and print its recipient (pass "var/lib/sops-nix" for a persistent root)
gen-sops-key host dir="persistent/var/lib/sops-nix":
    mkdir -p /tmp/extra-files/{{host}}/{{dir}}
    age-keygen -pq -o /tmp/extra-files/{{host}}/{{dir}}/key.txt

# Authorize a host's SSH key on its Hetzner Storage Box sub-account
storagebox-copy-id host:
    #!/usr/bin/env bash
    set -euo pipefail
    config=".#nixosConfigurations.{{host}}.config"
    user=$(nix eval --raw "$config.restic.hetzner.user")
    box="$user.your-storagebox.de"
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
    mkdir "$scratch/.ssh"
    printf '[%s]:23 %s\n' "$box" "$(nix eval --raw "$config.programs.ssh.knownHosts.\"[$box]:23\".publicKey")" > "$scratch/known_hosts"
    HOME="$scratch" ssh-copy-id -f -s -p 23 -o UserKnownHostsFile="$scratch/known_hosts" \
        -i "$PWD/modules/hosts/{{host}}/ssh_host_ed25519_key.pub" "$user@$box"

# Re-encrypt all sops secrets after updating .sops.yaml
sops-rekey:
    find secrets -name '*.yaml' -exec sops updatekeys {} \;

# Deploy a host using nixos-anywhere, regenerating its facter report
deploy host target: (_deploy host target "regenerate")

# Deploy a host using nixos-anywhere, reusing the committed facter report
deploy-keep-facter host target: (_deploy host target "keep")

[private]
_deploy host target facter:
    #!/usr/bin/env bash
    args=(--flake .#{{host}} --extra-files /tmp/extra-files/{{host}})
    if [ "{{facter}}" = "regenerate" ]; then
        args+=(--generate-hardware-config nixos-facter modules/hosts/{{host}}/facter.json)
    fi
    args+=({{target}})
    nix run github:nix-community/nixos-anywhere -- "${args[@]}"

# Clean up temporary key material
clean-keys:
    rm -rf /tmp/extra-files

# Show what a configuration would change on a deployed host
dry-activate host target=host: (_rebuild "dry-activate" host target)

# Activate a configuration on a deployed host without touching the bootloader
test host target=host: (_rebuild "test" host target)

# Stage a configuration on a deployed host for its next boot
boot host target=host: (_rebuild "boot" host target)

# Activate a configuration on a deployed host and make it the boot default
switch host target=host: (_rebuild "switch" host target)

# nixos-rebuild list-generations reads the local profile and ignores
# --target-host, so this has to run on the host itself.
[doc("List the generations on a deployed host")]
list-generations target:
    ssh {{target}} -- nixos-rebuild list-generations

# Reboot a deployed host
[confirm]
reboot target:
    ssh -t {{target}} -- sudo systemctl reboot

[private]
_rebuild operation host target:
    nixos-rebuild {{operation}} --flake .#{{host}} --build-host {{target}} --target-host {{target}} --ask-sudo-password
