{ self, ... }:
{
  configurations.nixos.mimir.module =
    { config, ... }:
    let
      musicDir = config.disko.devices.zpool.tank.datasets."data/music".options.mountpoint;

      squash = "all_squash,anonuid=${toString config.users.users.thesse.uid},anongid=${toString config.users.groups.media.gid}";
      export = access: "${access},sync,no_subtree_check,${squash}";
    in
    {
      imports = [ self.modules.nixos.nfs-server ];

      services.nfs.server.exports = ''
        ${musicDir} 10.0.10.11(${export "rw"}) 10.0.10.12(${export "ro"})
      '';

      systemd.tmpfiles.rules = [ "z ${musicDir} 2775 thesse media -" ];
    };
}
