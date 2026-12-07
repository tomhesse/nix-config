{ self, ... }:
{
  configurations.nixos.mimir.module =
    { config, ... }:
    let
      user = "homeassistant";
      id = 431;
      path = config.disko.devices.zpool.tank.datasets."backups/${user}".options.mountpoint;
    in
    {
      imports = [ self.modules.nixos.nfs-server ];

      services.nfs.server.exports = ''
        ${path} 10.0.20.20(rw,sync,no_subtree_check,all_squash,anonuid=${toString id},anongid=${toString id})
      '';

      users = {
        groups.${user}.gid = id;

        users.${user} = {
          isSystemUser = true;
          group = user;
          uid = id;
        };
      };

      systemd.tmpfiles.rules = [ "z ${path} 0700 ${user} ${user} -" ];
    };
}
