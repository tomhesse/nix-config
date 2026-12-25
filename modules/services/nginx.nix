{ config, self, ... }:
let
  inherit (config.homelab) domain;
in
{
  flake.modules.nixos.nginx = {
    imports = [ self.modules.nixos.acme ];

    services.nginx = {
      enable = true;

      recommendedTlsSettings = true;
      recommendedProxySettings = true;
      recommendedOptimisation = true;
      recommendedGzipSettings = true;

      virtualHosts."_" = {
        default = true;
        useACMEHost = domain;
        addSSL = true;

        locations."/".return = "404";
      };
    };

    users.users.nginx.extraGroups = [ "acme" ];

    networking.firewall.allowedTCPPorts = [
      80
      443
    ];
  };
}
