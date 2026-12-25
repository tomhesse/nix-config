{ config, self, ... }:
let
  inherit (config.homelab) domain;
in
{
  flake.modules.nixos.nginx =
    { lib, ... }:
    {
      imports = [ self.modules.nixos.acme ];

      options.services.nginx.virtualHosts = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            useACMEHost = lib.mkDefault domain;
            forceSSL = lib.mkDefault true;
          }
        );
      };

      config = {
        services.nginx = {
          enable = true;

          recommendedTlsSettings = true;
          recommendedProxySettings = true;
          recommendedOptimisation = true;
          recommendedGzipSettings = true;

          virtualHosts."_" = {
            default = true;
            addSSL = true;
            forceSSL = false;

            locations."/".return = "404";
          };
        };

        users.users.nginx.extraGroups = [ "acme" ];

        networking.firewall.allowedTCPPorts = [
          80
          443
        ];
      };
    };
}
