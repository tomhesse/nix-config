{ self, ... }:
{
  configurations.nixos.tyr.module =
    let
      persistent = {
        paths = [ "/persistent" ];
        exclude = [
          "**/steamapps/common"
          "**/steamapps/shadercache"
        ];
      };
    in
    {
      imports = [ self.modules.nixos.restic ];

      restic = {
        mimir.repos.persistent = persistent // {
          path = "/srv/backups/restic/tyr";
          at = "daily";
        };

        hetzner = {
          user = "u591202-sub2";
          repos.persistent = persistent // {
            at = "22:00";
          };
        };
      };
    };
}
