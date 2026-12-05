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
          };
        };
      };

      authelia.adminDomains = [ prowlarrHost ];

      services.nginx.virtualHosts = {
        # nixflix's server-level `return 444` would preempt the nginx module's 404 location.
        "_".extraConfig = lib.mkForce "";

        ${prowlarrHost}.locations."/".extraConfig = lib.mkAfter config.authelia.nginxAuthRequest;
      };

      sops.secrets."services/prowlarr/api-key" = hostSecret;
    };
}
