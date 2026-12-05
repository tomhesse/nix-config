{ inputs, self, ... }:
{
  allowedUnfree = [ "unrar" ];

  flake-file.inputs.nixflix = {
    url = "github:kiriwalawren/nixflix/v6.0.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos.nixflix =
    { config, lib, ... }:
    let
      domain = "shrimphouse.xyz";

      hostSecret = {
        sopsFile = ./hosts/${config.networking.hostName}/secrets/nixos.yaml;
      };

      hostOf = subdomain: "${subdomain}.${config.nixflix.reverseProxy.domain}";

      forwardAuthHosts = map hostOf [
        config.nixflix.prowlarr.subdomain
        config.nixflix.usenetClients.sabnzbd.subdomain
      ];

      serviceSecret = name: config.sops.secrets."services/${name}".path;

      indexerKey = name: serviceSecret "prowlarr/indexers/${name}";

      limitedTo = queries: grabs: {
        "baseSettings.queryLimit" = queries;
        "baseSettings.grabLimit" = grabs;
      };
    in
    {
      imports = [
        inputs.nixflix.nixosModules.default
        self.modules.nixos.acme
        self.modules.nixos.authelia
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      nixflix = {
        enable = true;

        mediaDir = "/srv/media";
        downloadsDir = "/srv/downloads";

        mediaUsers = [ "thesse" ];

        postgres.enable = true;

        nginx = {
          enable = true;
          inherit domain;
          enableACME = true;
          forceSSL = true;
        };

        prowlarr = {
          enable = true;

          config = {
            apiKey._secret = serviceSecret "prowlarr/api-key";

            hostConfig = {
              authenticationMethod = "external";
              username = null;
            };

            indexers = [
              {
                name = "NZBgeek";
                apiKey._secret = indexerKey "nzbgeek";
                priority = 10;
              }
              {
                name = "altHUB";
                apiKey._secret = indexerKey "althub";
                priority = 10;
              }
              {
                name = "AnimeTosho (Usenet)";
                # The original feed.animetosho.org shut down; the preset still points at it.
                baseUrl = "https://feed.animetosho.net";
                priority = 10;
              }
              (
                {
                  name = "NinjaCentral";
                  apiKey._secret = indexerKey "ninjacentral";
                  priority = 20;
                }
                // limitedTo 2000 450
              )
              (
                {
                  name = "DrunkenSlug";
                  apiKey._secret = indexerKey "drunkenslug";
                  priority = 30;
                }
                // limitedTo 1000 100
              )
            ];
          };
        };

        usenetClients.sabnzbd = {
          enable = true;

          settings.misc = {
            api_key._secret = serviceSecret "sabnzbd/api-key";
            nzb_key._secret = serviceSecret "sabnzbd/nzb-key";
          };
        };
      };

      authelia.adminDomains = forwardAuthHosts;

      services.nginx.virtualHosts = {
        # nixflix's server-level `return 444` would preempt the nginx module's 404 location.
        "_".extraConfig = lib.mkForce "";
      }
      // lib.genAttrs forwardAuthHosts (_: {
        locations."/".extraConfig = lib.mkAfter config.authelia.nginxAuthRequest;
      });

      sops.secrets = lib.genAttrs (
        [
          "services/prowlarr/api-key"
          "services/sabnzbd/api-key"
          "services/sabnzbd/nzb-key"
        ]
        ++ map (name: "services/prowlarr/indexers/${name}") [
          "althub"
          "drunkenslug"
          "ninjacentral"
          "nzbgeek"
        ]
      ) (_: hostSecret);
    };
}
