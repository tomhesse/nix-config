{
  flake.modules.nixos.networkmanager =
    { config, ... }:
    let
      stateDirectories = [
        "/etc/NetworkManager/system-connections"
        "/var/lib/NetworkManager"
      ];
    in
    {
      sops = {
        secrets = {
          "wireless/Shrimphouse".sopsFile = config.sops.sharedSecretsFile;
          "wireless/Tom's iPhone".sopsFile = config.sops.sharedSecretsFile;
        };

        templates.networkmanager = {
          content = ''
            PSK_SHRIMPHOUSE=${config.sops.placeholder."wireless/Shrimphouse"}
            PSK_TOMS_IPHONE=${config.sops.placeholder."wireless/Tom's iPhone"}
          '';
          restartUnits = [ "NetworkManager-ensure-profiles.service" ];
        };
      };

      hardware.facter.detected.dhcp.enable = false;

      networking.networkmanager = {
        enable = true;
        ensureProfiles = {
          environmentFiles = [ config.sops.templates.networkmanager.path ];
          profiles.Shrimphouse = {
            connection = {
              id = "Shrimphouse";
              type = "wifi";
            };
            wifi.ssid = "Shrimphouse";
            wifi-security = {
              key-mgmt = "sae";
              psk = "$PSK_SHRIMPHOUSE";
            };
            ipv4.method = "auto";
            ipv6.method = "auto";
          };
          profiles."Tom's iPhone" = {
            connection = {
              id = "Tom's iPhone";
              type = "wifi";
              autoconnect-priority = -1;
              metered = 1;
            };
            wifi.ssid = "Tom's iPhone";
            wifi-security = {
              key-mgmt = "wpa-psk";
              psk = "$PSK_TOMS_IPHONE";
            };
            ipv4.method = "auto";
            ipv6.method = "auto";
          };
        };
      };

      environment.persistence."/persistent".directories = [
        {
          directory = "/etc/NetworkManager/system-connections";
          mode = "0700";
        }
        "/var/lib/NetworkManager"
      ];

      systemd.services.NetworkManager.unitConfig.RequiresMountsFor = stateDirectories;
    };
}
