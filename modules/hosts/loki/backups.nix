{ self, ... }:
{
  configurations.nixos.loki.module = {
    imports = [ self.modules.nixos.restic ];

    restic = {
      mimir.repos.persistent = {
        path = "/srv/backups/restic/loki";
        paths = [ "/persistent" ];
        at = "daily";
      };

      hetzner = {
        user = "u591202-sub3";

        repos.persistent = {
          paths = [ "/persistent" ];
          at = "21:00";
        };
      };
    };
  };
}
