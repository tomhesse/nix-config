{ self, ... }:
{
  flake.modules.nixos.paperless =
    { config, ... }:
    let
      domain = "shrimphouse.xyz";
      host = "paperless.${domain}";

      paperlessSecret = {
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

      services.paperless = {
        enable = true;

        domain = host;
        configureNginx = true;
        configureTika = true;
        database.createLocally = true;

        tesseractLanguages = null;

        environmentFile = config.sops.templates."paperless-env".path;

        settings = {
          PAPERLESS_OCR_LANGUAGE = "deu+eng";

          PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
          PAPERLESS_SOCIAL_AUTO_SIGNUP = true;
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = "admins";
          PAPERLESS_DISABLE_REGULAR_LOGIN = true;
          PAPERLESS_REDIRECT_LOGIN_TO_SSO = true;

          PAPERLESS_EMAIL_HOST = "smtp.tem.scaleway.com";
          PAPERLESS_EMAIL_PORT = 465;
          PAPERLESS_EMAIL_USE_SSL = true;
          PAPERLESS_EMAIL_HOST_USER = "608deeb4-b226-44f7-bb38-4354d8029c7e";
          PAPERLESS_EMAIL_FROM = "Paperless <paperless@${config.msmtp.senderDomain}>";

          PAPERLESS_AI_ENABLED = true;
          PAPERLESS_AI_LLM_BACKEND = "openai-like";
          PAPERLESS_AI_LLM_ENDPOINT = "https://api.scaleway.ai/v1";
          PAPERLESS_AI_LLM_MODEL = "qwen3.6-35b-a3b";
          PAPERLESS_AI_LLM_OUTPUT_LANGUAGE = "German";
        };
      };

      services.nginx.virtualHosts.${host} = {
        useACMEHost = domain;
        extraConfig = "client_max_body_size 100M;";
      };

      authelia.oidcClients.paperless = {
        name = "Paperless";
        redirectUris = [ "https://${host}/accounts/oidc/authelia/login/callback/" ];
        secretDigest = "services/paperless/oidc-client-secret-digest";
        group = "paperless";
      };

      sops = {
        secrets = {
          "services/paperless/ai-api-key" = paperlessSecret;
          "services/paperless/oidc-client-secret" = paperlessSecret;
          "services/paperless/oidc-client-secret-digest" = paperlessSecret;
          "services/paperless/smtp-password" = paperlessSecret;
        };

        templates."paperless-env" = {
          owner = config.services.paperless.user;
          restartUnits = [
            "paperless-task-queue.service"
            "paperless-web.service"
          ];

          content = ''
            PAPERLESS_AI_LLM_API_KEY='${config.sops.placeholder."services/paperless/ai-api-key"}'
            PAPERLESS_EMAIL_HOST_PASSWORD='${config.sops.placeholder."services/paperless/smtp-password"}'
            PAPERLESS_SOCIALACCOUNT_PROVIDERS='${
              builtins.toJSON {
                openid_connect = {
                  SCOPE = [
                    "openid"
                    "profile"
                    "email"
                    "groups"
                  ];
                  OAUTH_PKCE_ENABLED = true;
                  APPS = [
                    {
                      provider_id = "authelia";
                      name = "Authelia";
                      client_id = "paperless";
                      secret = config.sops.placeholder."services/paperless/oidc-client-secret";
                      settings = {
                        server_url = "https://auth.${domain}";
                        token_auth_method = "client_secret_post";
                      };
                    }
                  ];
                };
              }
            }'
          '';
        };
      };
    };
}
