{ inputs, ... }:
{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos.sops =
    { config, lib, ... }:
    let
      persistent = config.environment.persistence."/persistent".enable;
      keyDir = "${lib.optionalString persistent "/persistent"}/var/lib/sops-nix";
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

      config = {
        sops = {
          defaultSopsFile = ../../../secrets/hosts/${config.networking.hostName}/nixos.yaml;
          age.keyFile = "${keyDir}/key.txt";
          age.sshKeyPaths = map (key: key.path) keys;
        };

        environment.persistCleanup.ignoredPaths = lib.optional persistent keyDir;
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
