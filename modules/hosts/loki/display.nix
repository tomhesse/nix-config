{ self, ... }:
{
  configurations.nixos.loki.module =
    { pkgs, ... }:
    {
      imports = [ self.modules.nixos.desk-monitors ];

      home-manager.users.thesse.wallpaper = pkgs.fetchurl {
        url = "https://w.wallhaven.cc/full/k8/wallhaven-k899o7.png";
        sha256 = "sha256-36sgTh1D/8KQlLhx/ZfhwFyoXfO59JoOBZnJFPjligM=";
      };

      monitors = {
        eDP-1 = {
          resolution = "2880x1920";
          refreshRate = 120;
          scale = 2;
          position.x = 560;
          position.y = 1440;
          primary = true;
        };
      };
    };
}
