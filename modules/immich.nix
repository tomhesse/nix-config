{ self, ... }:
{
  flake.modules.nixos.immich =
    { config, ... }:
    let
      domain = "shrimphouse.xyz";
      host = "photos.${domain}";

      cfg = config.services.immich;

      immichSecret = {
        sopsFile = ./hosts/${config.networking.hostName}/secrets/nixos.yaml;
      };
    in
    {
      imports = [
        self.modules.nixos.authelia
        self.modules.nixos.msmtp
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      nixpkgs.overlays = [
        (_: prev: {
          pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
            (_: pyPrev: {
              # HACK: openexr 3.5.4 pins newer build tools than nixos-26.11 ships, which breaks
              # immich-ml through pillow-jxl-plugin. Drop once NixOS/nixpkgs#601538 is in the channel.
              openexr = pyPrev.openexr.overridePythonAttrs {
                postPatch = ''
                  sed -i 's/==[^"]*"/"/g' pyproject.toml
                '';
              };
            })
          ];
        })
      ];

      services.immich = {
        enable = true;

        settings = {
          server.externalDomain = "https://${host}";

          storageTemplate.enabled = true;

          machineLearning = {
            clip.modelName = "ViT-SO400M-16-SigLIP2-256__webli";
            facialRecognition.minScore = 0.6;
            ocr.modelName = "LATIN__PP-OCRv5_mobile";
          };

          passwordLogin.enabled = false;

          oauth = {
            enabled = true;
            issuerUrl = "https://auth.${domain}";
            clientId = "immich";
            clientSecret._secret = config.sops.secrets."services/immich/oidc-client-secret".path;
            scope = "openid email profile immich_role";
            buttonText = "Login with Authelia";
            autoLaunch = true;
          };

          notifications.smtp = {
            enabled = true;
            from = "Immich <immich@${config.msmtp.senderDomain}>";

            transport = {
              host = "smtp.tem.scaleway.com";
              port = 465;
              secure = true;
              username = "608deeb4-b226-44f7-bb38-4354d8029c7e";
              password._secret = config.sops.secrets."services/immich/smtp-password".path;
            };
          };
        };
      };

      services.nginx.virtualHosts.${host} = {
        useACMEHost = domain;
        forceSSL = true;

        locations."/" = {
          proxyPass = "http://${cfg.host}:${toString cfg.port}";
          proxyWebsockets = true;

          extraConfig = ''
            client_max_body_size 50000M;
            proxy_read_timeout 600s;
            proxy_send_timeout 600s;
            send_timeout 600s;
          '';
        };
      };

      authelia.oidcClients.immich = {
        name = "Immich";
        redirectUris = [
          "https://${host}/auth/login"
          "https://${host}/user-settings"
          "app.immich:///oauth-callback"
        ];
        secretDigest = "services/immich/oidc-client-secret-digest";
        group = "immich";
        claims.immich_role = "'admins' in groups ? 'admin' : 'user'";
      };

      sops.secrets = {
        "services/immich/oidc-client-secret" = immichSecret;
        "services/immich/oidc-client-secret-digest" = immichSecret;
        "services/immich/smtp-password" = immichSecret;
      };
    };
}
