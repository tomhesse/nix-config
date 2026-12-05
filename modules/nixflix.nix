{ inputs, self, ... }:
{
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

      prowlarrHost = "${config.nixflix.prowlarr.subdomain}.${config.nixflix.reverseProxy.domain}";

      indexerKey = name: config.sops.secrets."services/prowlarr/indexers/${name}".path;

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
            apiKey._secret = config.sops.secrets."services/prowlarr/api-key".path;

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
      };

      authelia.adminDomains = [ prowlarrHost ];

      services.nginx.virtualHosts = {
        # nixflix's server-level `return 444` would preempt the nginx module's 404 location.
        "_".extraConfig = lib.mkForce "";

        ${prowlarrHost}.locations."/".extraConfig = lib.mkAfter config.authelia.nginxAuthRequest;
      };

      sops.secrets = {
        "services/prowlarr/api-key" = hostSecret;
      }
      // lib.genAttrs (map (name: "services/prowlarr/indexers/${name}") [
        "althub"
        "drunkenslug"
        "ninjacentral"
        "nzbgeek"
      ]) (_: hostSecret);
    };
}
