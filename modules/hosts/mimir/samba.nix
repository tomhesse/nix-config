{ self, ... }:
{
  configurations.nixos.mimir.module =
    { config, ... }:
    let
      user = "macmini";
      id = 430;
      path = config.disko.devices.zpool.tank.datasets."backups/timemachine/${user}".options.mountpoint;
      passwordSecret = "services/samba/${user}/password";
    in
    {
      imports = [
        self.modules.nixos.notify-failure
        self.modules.nixos.samba
      ];

      services.samba.settings.${user} = {
        inherit path;
        "valid users" = user;
        "force user" = user;
        "force group" = user;
        writable = "yes";
        browsable = "yes";
        "vfs objects" = "catia fruit streams_xattr";
        "fruit:time machine" = "yes";
        "fruit:time machine max size" = "1T";
      };

      users = {
        groups.${user}.gid = id;

        users.${user} = {
          isSystemUser = true;
          group = user;
          uid = id;
        };
      };

      systemd = {
        tmpfiles.rules = [ "z ${path} 0700 ${user} ${user} -" ];

        services."samba-${user}-password" = {
          wantedBy = [ "multi-user.target" ];
          after = [ "samba-smbd.service" ];
          onFailure = [ "notify-failure@%N.service" ];

          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };

          script = ''
            pw=$(cat ${config.sops.secrets.${passwordSecret}.path})
            printf '%s\n%s\n' "$pw" "$pw" | ${config.services.samba.package}/bin/smbpasswd -s -a ${user}
          '';
        };
      };

      sops.secrets.${passwordSecret}.restartUnits = [ "samba-${user}-password.service" ];
    };
}
