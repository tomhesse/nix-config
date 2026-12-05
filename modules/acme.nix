{
  flake.modules.nixos.acme =
    { config, ... }:
    let
      domain = "shrimphouse.xyz";
    in
    {
      security.acme = {
        acceptTerms = true;

        certs.${domain} = {
          domain = "*.${domain}";
          email = "hostmaster@${domain}";

          dnsProvider = "scaleway";
          dnsResolver = "1.1.1.1:53,9.9.9.9:53";

          credentialFiles.SCW_SECRET_KEY_FILE = config.sops.secrets."services/acme/scaleway-secret-key".path;
        };
      };

      sops.secrets."services/acme/scaleway-secret-key" = {
        sopsFile = ./hosts/${config.networking.hostName}/secrets/nixos.yaml;
      };
    };
}
