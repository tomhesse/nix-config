{
  configurations.nixos.mimir.module =
    { config, lib, ... }:
    let
      homeassistant = "10.0.20.20";

      hostOf = subdomain: "${subdomain}.${config.nixflix.reverseProxy.domain}";

      probes = {
        ${hostOf config.nixflix.prowlarr.subdomain} = "/ping";
        ${hostOf config.nixflix.usenetClients.sabnzbd.subdomain} = "/api";
      };
    in
    {
      services.nginx.virtualHosts = lib.mapAttrs (host: path: {
        locations."= ${path}" = {
          inherit (config.services.nginx.virtualHosts.${host}.locations."/") proxyPass;
          extraConfig = ''
            satisfy any;
            allow ${homeassistant};
            deny all;
            ${config.authelia.nginxAuthRequest}
          '';
        };
      }) probes;
    };
}
