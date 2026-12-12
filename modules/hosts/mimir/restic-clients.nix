{
  configurations.nixos.mimir.module =
    { config, lib, ... }:
    let
      clients = {
        loki = 420;
        tyr = 421;
      };

      path = host: config.disko.devices.zpool.tank.datasets."backups/restic/${host}".options.mountpoint;
    in
    {
      users = {
        groups = lib.mapAttrs' (host: id: lib.nameValuePair "restic-${host}" { gid = id; }) clients;

        users = lib.mapAttrs' (
          host: id:
          lib.nameValuePair "restic-${host}" {
            isSystemUser = true;
            group = "restic-${host}";
            uid = id;
            home = path host;
            useDefaultShell = true;
            openssh.authorizedKeys.keys = [
              "restrict ${builtins.readFile ../${host}/ssh_host_ed25519_key.pub}"
            ];
          }
        ) clients;
      };

      systemd.tmpfiles.rules = lib.mapAttrsToList (
        host: _: "z ${path host} 0700 restic-${host} restic-${host} -"
      ) clients;
    };
}
