{
  flake.modules.nixos.user-thesse =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      sops.secrets."users/thesse/password" = {
        sopsFile = config.sops.sharedSecretsFile;
        neededForUsers = true;
      };
      sops.secrets."users/thesse/age-key" = {
        sopsFile = config.sops.sharedSecretsFile;
        owner = "thesse";
      };

      users.users.thesse = {
        isNormalUser = true;
        uid = 1000;
        description = "Tom Hesse";
        shell = pkgs.fish;
        hashedPasswordFile = config.sops.secrets."users/thesse/password".path;
        extraGroups = [
          "wheel"
        ]
        ++ lib.optional config.networking.networkmanager.enable "networkmanager";
        openssh.authorizedKeys.keyFiles = [ ./ssh.pub ];
      };

      home-manager.users.thesse = { };

      systemd.tmpfiles.rules = lib.mkIf config.services.accounts-daemon.enable [
        "d /var/lib/AccountsService/users 0700 root root -"
        "f+ /var/lib/AccountsService/users/thesse 0600 root root - [User]\\nIcon=${./avatar.jpg}\\n"
      ];

    };
}
