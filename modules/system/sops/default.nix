{ inputs, ... }:
{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos.sops =
    { config, lib, ... }:
    let
      isEd25519 = key: key.type == "ed25519";
      keys = builtins.filter isEd25519 config.services.openssh.hostKeys;
    in
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      options.sops.sharedSecretsFile = lib.mkOption {
        type = lib.types.path;
        default = ../../../secrets/nixos.yaml;
        description = "The sops file holding the secrets every host shares.";
      };

      config.sops = {
        defaultSopsFile = ../../../secrets/hosts/${config.networking.hostName}/nixos.yaml;
        age.sshKeyPaths = map (key: key.path) keys;
      };
    };

  flake.modules.homeManager.sops =
    {
      config,
      osConfig ? null,
      ...
    }:
    {
      imports = [ inputs.sops-nix.homeManagerModules.sops ];

      sops = {
        defaultSopsFile = ../../../secrets + "/${config.home.username}.yaml";
        age.keyFile =
          if osConfig != null then
            osConfig.sops.secrets."users/${config.home.username}/age-key".path
          else
            "${config.home.homeDirectory}/.config/sops/age/keys.txt";
      };
    };
}
