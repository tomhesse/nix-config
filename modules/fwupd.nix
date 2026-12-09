{
  flake.modules.nixos.fwupd = {
    services.fwupd.enable = true;

    environment.persistence."/persistent".directories = [
      "/var/lib/fwupd"
    ];
  };
}
