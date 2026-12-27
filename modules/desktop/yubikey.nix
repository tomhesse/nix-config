{
  flake.modules.nixos.yubikey = {
    programs.yubikey-manager.enable = true;
    programs.yubikey-touch-detector.enable = true;
  };

  flake.modules.homeManager.yubikey =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.age-plugin-yubikey ];

      programs.gpg.scdaemonSettings.disable-ccid = true;
    };
}
