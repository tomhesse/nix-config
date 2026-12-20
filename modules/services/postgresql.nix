{ self, ... }:
{
  flake.modules.nixos.postgresql =
    { pkgs, ... }:
    {
      imports = [ self.modules.nixos.notify-failure ];

      services.postgresql = {
        enable = true;
        package = pkgs.postgresql_18;
      };

      services.postgresqlBackup = {
        enable = true;
        compression = "zstd";
      };

      systemd.services.postgresqlBackup.onFailure = [ "notify-failure@%N.service" ];
    };
}
