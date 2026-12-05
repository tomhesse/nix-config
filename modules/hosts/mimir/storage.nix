{
  configurations.nixos.mimir.module = {
    boot = {
      kernelParams = [ "zfs.zfs_arc_max=${toString (8 * 1024 * 1024 * 1024)}" ];

      zfs.extraPools = [ "tank" ];
    };

    disko.zfs.enable = true;

    environment.persistence."/persistent".enable = false;

    networking.hostId = "2756636f";
  };
}
