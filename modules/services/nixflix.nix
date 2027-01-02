{
  config,
  inputs,
  self,
  ...
}:
let
  inherit (config.homelab) adminAddress domain mail;
in
{
  allowedUnfree = [ "unrar" ];

  flake-file.inputs.nixflix = {
    url = "github:kiriwalawren/nixflix/v7.2.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos.nixflix =
    {
      config,
      lib,
      ...
    }:
    let
      hostOf = subdomain: "${subdomain}.${config.nixflix.reverseProxy.domain}";

      forwardAuthHosts = map hostOf [
        config.nixflix.prowlarr.subdomain
        config.nixflix.usenetClients.sabnzbd.subdomain
      ];

      serviceSecret = name: config.sops.secrets."services/${name}".path;

      oidcApps = {
        radarr = "Radarr";
        sonarr = "Sonarr";
      };

      oidcApp = name: {
        enable = true;

        config = {
          apiKey._secret = serviceSecret "${name}/api-key";

          hostConfig = {
            authenticationMethod = "oidc";
            username = null;

            oidc = {
              authority = config.authelia.issuerUrl;
              clientId = name;
              clientSecret._secret = serviceSecret "${name}/oidc-client-secret";
              userIdentifier = "contact@tomhesse.xyz";
            };
          };
        };
      };

      indexerKey = name: serviceSecret "prowlarr/indexers/${name}";

      usenetServers = [
        "eweka"
        "usenetprime-prime"
        "usenetprime-x"
      ];

      # Plain bytes: sabnzbd reads a G suffix as GiB, but providers sell blocks in decimal GB.
      megabytes = n: toString (n * 1000 * 1000);

      usenetServer =
        name: settings:
        {
          inherit name;
          username._secret = serviceSecret "sabnzbd/servers/${name}/username";
          password._secret = serviceSecret "sabnzbd/servers/${name}/password";
          port = 563;
          ssl = true;
          ssl_verify = "strict";
        }
        // settings;

      unwantedExtensions = [
        "ade"
        "adp"
        "app"
        "application"
        "appref-ms"
        "asp"
        "aspx"
        "asx"
        "bas"
        "bat"
        "bgi"
        "cab"
        "cer"
        "chm"
        "cmd"
        "cnt"
        "com"
        "cpl"
        "crt"
        "csh"
        "der"
        "diagcab"
        "exe"
        "fxp"
        "gadget"
        "grp"
        "hlp"
        "hpj"
        "hta"
        "htc"
        "inf"
        "ins"
        "iso"
        "isp"
        "its"
        "jar"
        "jnlp"
        "js"
        "jse"
        "ksh"
        "lnk"
        "mad"
        "maf"
        "mag"
        "mam"
        "maq"
        "mar"
        "mas"
        "mat"
        "mau"
        "mav"
        "maw"
        "mcf"
        "mda"
        "mdb"
        "mde"
        "mdt"
        "mdw"
        "mdz"
        "msc"
        "msh"
        "msh1"
        "msh2"
        "mshxml"
        "msh1xml"
        "msh2xml"
        "msi"
        "msp"
        "mst"
        "msu"
        "ops"
        "osd"
        "pcd"
        "pif"
        "pl"
        "plg"
        "prf"
        "prg"
        "printerexport"
        "ps1"
        "ps1xml"
        "ps2"
        "ps2xml"
        "psc1"
        "psc2"
        "psd1"
        "psdm1"
        "pst"
        "py"
        "pyc"
        "pyo"
        "pyw"
        "pyz"
        "pyzw"
        "reg"
        "scf"
        "scr"
        "sct"
        "shb"
        "shs"
        "sln"
        "theme"
        "tmp"
        "url"
        "vb"
        "vbe"
        "vbp"
        "vbs"
        "vcxproj"
        "vhd"
        "vhdx"
        "vsmacros"
        "vsw"
        "webpnp"
        "website"
        "ws"
        "wsc"
        "wsf"
        "wsh"
        "xbap"
        "xll"
        "xnk"
      ];

      limitedTo = queries: grabs: {
        "baseSettings.queryLimit" = queries;
        "baseSettings.grabLimit" = grabs;
      };

      smtp = {
        server = mail.relay.host;
        inherit (mail.relay) port username;
      };

      sender = name: "${name}@${mail.senderDomain}";

      quietEvents = {
        prowlarr = [
          "onGrab"
          "onApplicationUpdate"
        ];

        radarr = [
          "onGrab"
          "onDownload"
          "onUpgrade"
          "onMovieAdded"
          "onMovieDelete"
          "onMovieFileDelete"
          "onMovieFileDeleteForUpgrade"
          "onApplicationUpdate"
        ];

        sonarr = [
          "onGrab"
          "onDownload"
          "onUpgrade"
          "onImportComplete"
          "onSeriesAdd"
          "onSeriesDelete"
          "onEpisodeFileDelete"
          "onEpisodeFileDeleteForUpgrade"
          "onApplicationUpdate"
        ];
      };

      smtpConsumers =
        lib.genAttrs (
          [
            "prowlarr"
            "seerr"
          ]
          ++ lib.attrNames oidcApps
        ) (name: "${name}-notifications.service")
        // {
          sabnzbd = "sabnzbd.service";
        };

      arrEmail =
        name:
        {
          enable = true;
          useEncryption = 1;
          password._secret = serviceSecret "${name}/smtp-password";
          from = sender name;

          onHealthIssue = true;
          onHealthRestored = true;
        }
        // lib.genAttrs quietEvents.${name} (_: false);
    in
    {
      imports = [
        inputs.nixflix.nixosModules.default
        self.modules.nixos.acme
        self.modules.nixos.authelia
        self.modules.nixos.lldap
        self.modules.nixos.msmtp
        self.modules.nixos.nginx
        self.modules.nixos.postgresql
      ];

      nixflix = lib.recursiveUpdate (lib.mapAttrs (name: _: oidcApp name) oidcApps) {
        enable = true;

        radarr = {
          anime.enable = true;
          config.mediaManagement.downloadPropersAndRepacks = "doNotPrefer";
        };

        sonarr = {
          anime.enable = true;
          config.mediaManagement.downloadPropersAndRepacks = "doNotPrefer";
        };

        mediaDir = "/srv/data/media";
        downloadsDir = "/srv/data";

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
                vipExpiration = "2028-05-27";
              }
              {
                name = "altHUB";
                apiKey._secret = indexerKey "althub";
                priority = 10;
                vipExpiration = "2029-11-30";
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
                  vipExpiration = "2029-05-17";
                }
                // limitedTo 2000 450
              )
              (
                {
                  name = "DrunkenSlug";
                  apiKey._secret = indexerKey "drunkenslug";
                  priority = 30;
                  vipExpiration = "2028-03-21";
                }
                // limitedTo 1000 100
              )
            ];
          };
        };

        recyclarr = {
          enable = true;

          cleanupUnmanagedProfiles = {
            enable = true;
            managedProfiles = [
              "[SQP] SQP-1 (1080p)"
              "WEB-1080p (Alternative)"
              "[German] HD Bluray + WEB"
              "[Anime] Remux-1080p"
            ];
          };

          config.sonarr.sonarr.quality_profiles = [
            {
              trash_id = "9d142234e45d6143785ac55f5a9e8dc9"; # WEB-1080p (Alternative)
              reset_unmatched_scores.enabled = true;
            }
            {
              trash_id = "dca7e5e9e99c703bcbdaaa471dd40e98"; # [German] HD Bluray + WEB
              reset_unmatched_scores.enabled = true;
            }
            {
              trash_id = "20e0fc959f1f1704bed501f23bdae76f"; # [Anime] Remux-1080p
              reset_unmatched_scores.enabled = true;
            }
          ];
        };

        jellyfin = {
          enable = true;

          apiKey._secret = serviceSecret "jellyfin/api-key";

          system = {
            serverName = "Shrimpflix";
            metadataCountryCode = "DE";
            trickplayOptions.enableKeyFrameOnlyExtraction = true;

            pluginRepositories.Chaosflix = {
              url = "https://raw.githubusercontent.com/praetorianer777/chaosflix-jellyfin/2bbb2f1eaec5952874a465d4187a461e61d1df70/manifest.json";
              hash = "sha256-+P4Hh3TDL/Fitr9uQzHTwIvKoZZbNC1xo0NnG18/cfA=";
            };
          };

          encoding = {
            enableThrottling = true;
            enableSegmentDeletion = true;
            downMixStereoAlgorithm = "Dave750";
          };

          libraries =
            let
              fetchers = type: metadata: images: {
                inherit type;
                metadataFetchers = metadata;
                metadataFetcherOrder = metadata;
                imageFetchers = images;
                imageFetcherOrder = images;
              };

              episodeImages = [
                "TheTVDB"
                "Embedded Image Extractor"
                "Screen Grabber"
              ];

              common = {
                enableEmbeddedTitles = false;
                enableEmbeddedEpisodeInfos = false;
                subtitleDownloadLanguages = [
                  "deu"
                  "eng"
                ];
              };

              series = common // {
                typeOptions = lib.mkForce [
                  (fetchers "Series" [ "TheTVDB" "TheMovieDb" "The Open Movie Database" ] [ "TheTVDB" "TheMovieDb" ])
                  (fetchers "Season" [ "TheTVDB" "TheMovieDb" ] [ "TheTVDB" "TheMovieDb" ])
                  (fetchers "Episode" [ "TheTVDB" "The Open Movie Database" ] episodeImages)
                ];
              };
            in
            {
              Movies = common;
              "Anime Movies" = common;
              Shows = series;
              Anime = series;
            };

          users.nixflix = {
            password._secret = serviceSecret "jellyfin/admin-password";
            policy.isAdministrator = true;
          };

          plugins = {
            "Intro Skipper".enable = true;
            "Playback Reporting".enable = true;
            "TMDb Box Sets".enable = true;
            TheTVDB = {
              enable = true;

              config = {
                UpdateSeriesScheduledTask = true;
                UpdateSeasonScheduledTask = true;
                UpdateEpisodeScheduledTask = true;
              };
            };
            Trakt.enable = true;

            "File Transformation".enable = true;

            Chaosflix = {
              enable = true;

              package = inputs.nixflix.lib.jellyfinPlugins.fromRepo {
                repository = "Chaosflix";
                version = "0.4.0.0";
                hash = "sha256-qEZkpbgL2TrU91ffEQKE1oXI72pxEWgEuJikCt6D1hQ=";
              };
            };

            Moonbase = {
              enable = true;

              config = {
                SeerrEnabled = true;
                SeerrUrl = "http://localhost:${toString config.nixflix.seerr.port}";
                PublicServerUrl = "https://${hostOf config.nixflix.jellyfin.subdomain}";
                SeerrWebhookSecret._secret = serviceSecret "jellyfin/moonbase-webhook-secret";
                MdblistApiKey._secret = serviceSecret "jellyfin/mdblist-api-key";
                TmdbApiKey._secret = serviceSecret "jellyfin/tmdb-api-key";

                AnimeMarkersEnabled = true;
              };
            };

            subbuzz = {
              enable = true;

              config = {
                EnableOpenSubtitles = true;
                OpenSubUserName._secret = serviceSecret "jellyfin/opensubtitles-username";
                OpenSubPassword._secret = serviceSecret "jellyfin/opensubtitles-password";

                # HACK: subbuzz 1.5.1.0 crashes on Subdl's relative download redirects;
                # re-enable once a release fixes it.
                EnableSubdlCom = false;
                SubdlApiKey._secret = serviceSecret "jellyfin/subdl-api-key";

                EnableSubSource = true;
                SubSourceApiKey._secret = serviceSecret "jellyfin/subsource-api-key";
              };
            };

            "Subtitle Extract" = {
              enable = true;
              config.ExtractionDuringLibraryScan = true;
            };

            "LDAP Authentication" = {
              enable = true;
              apiName = "LDAP-Auth";

              config =
                let
                  baseDn = config.services.lldap.settings.ldap_base_dn;
                  memberOf = group: "(memberOf=cn=${group},ou=groups,${baseDn})";
                in
                {
                  LdapServer = "localhost";
                  LdapPort = config.services.lldap.settings.ldap_port;
                  UseSsl = false;
                  UseStartTls = false;

                  LdapBindUser = "uid=jellyfin,ou=people,${baseDn}";
                  LdapBindPassword._secret = serviceSecret "jellyfin/ldap-password";

                  LdapBaseDn = "ou=people,${baseDn}";
                  LdapSearchFilter = memberOf "users";
                  LdapAdminFilter = memberOf "admins";
                  LdapSearchAttributes = "uid, mail, displayName";
                  LdapUidAttribute = "uid";
                  LdapUsernameAttribute = "uid";

                  CreateUsersFromLdap = true;
                  EnableAllFolders = true;
                  EnableLdapProfileImageSync = true;
                  PasswordResetUrl = "${config.services.lldap.settings.http_url}/reset-password/step1";
                };
            };
          };
        };

        navidrome = {
          enable = true;

          environmentFile = config.sops.templates."navidrome-env".path;

          settings = {
            MusicFolder = "${config.nixflix.mediaDir}/music";
            Agents = "lastfm,deezer,listenbrainz";

            AlbumPlayCountMode = "normalized";
            EnableDownloads = false;
            EnableSharing = false;
            EnableStarRating = false;

            Scanner = {
              PurgeMissing = "full";
              Schedule = "0 4 * * *";
            };
          };

          users.thesse = {
            userName = "thesse";
            isAdmin = true;
            password._secret = serviceSecret "navidrome/admin-password";
          };
        };

        seerr = {
          enable = true;

          apiKey._secret = serviceSecret "seerr/api-key";
          subdomain = "requests";

          settings = {
            users = {
              localLogin = false;
              syncJellyfinAdmins = true;
            };
            network.trustProxy = true;
            metadata = {
              tv = "tvdb";
              anime = "tvdb";
            };
          };
        };

        notif.email =
          smtp
          // lib.genAttrs ([ "prowlarr" ] ++ lib.attrNames oidcApps) arrEmail
          // {
            to = [ adminAddress ];

            seerr = {
              enable = true;
              useEncryption = 1;
              password._secret = serviceSecret "seerr/smtp-password";
              from = sender "seerr";
              senderName = "Seerr";
              userEmailRequired = true;
            };
          };

        notif.webhook.seerr = {
          enable = true;
          url = "http://${config.nixflix.jellyfin.connectionAddress}:${toString config.nixflix.jellyfin.network.internalHttpPort}/Moonfin/Seerr/Webhook";
          headers = [
            {
              key = "X-Moonfin-Webhook-Secret";
              value._secret = serviceSecret "jellyfin/moonbase-webhook-secret";
            }
          ];
        };

        usenetClients.sabnzbd = {
          enable = true;

          settings = {
            misc = {
              api_key._secret = serviceSecret "sabnzbd/api-key";
              nzb_key._secret = serviceSecret "sabnzbd/nzb-key";

              unwanted_extensions = lib.concatStringsSep ", " unwantedExtensions;
              unwanted_extensions_mode = 0;
              action_on_unwanted_extensions = 2;
              pause_on_pwrar = 2;
              pre_check = false;
              direct_unpack = true;

              email_server = "${smtp.server}:${toString smtp.port}";
              email_account = smtp.username;
              email_pwd._secret = serviceSecret "sabnzbd/smtp-password";
              email_from = sender "sabnzbd";
              email_to = adminAddress;
              email_endjob = "on error";
              email_full = true;
            };

            servers = [
              (usenetServer "eweka" {
                displayname = "Eweka";
                host = "news.eweka.nl";
                connections = 50;
                priority = 0;
              })
              (usenetServer "usenetprime-prime" {
                displayname = "UsenetPrime Prime block";
                host = "eu.usenetprime.com";
                connections = 50;
                priority = 1;
                optional = true;
                quota = megabytes 2000000;
              })
              (usenetServer "usenetprime-x" {
                displayname = "UsenetPrime X block";
                host = "bonus.usenetprime.com";
                connections = 20;
                priority = 2;
                optional = true;
                quota = megabytes 1996800;
              })
            ];
          };
        };
      };

      lldap.serviceAccounts.jellyfin = {
        email = "jellyfin@${domain}";
        groups = [ "lldap_strict_readonly" ];
        password_file = serviceSecret "jellyfin/ldap-password";
      };

      authelia = {
        forwardAuthDomains = lib.genAttrs forwardAuthHosts (_: { });

        oidcClients = lib.mapAttrs (name: title: {
          name = title;
          redirectUris = [ "https://${hostOf config.nixflix.${name}.subdomain}/signin-oidc" ];
          secretDigest = "services/${name}/oidc-client-secret-digest";
        }) oidcApps;
      };

      services.nginx.virtualHosts = {
        # nixflix's server-level `return 444` would preempt the nginx module's 404 location.
        "_".extraConfig = lib.mkForce "";
      };

      sops.secrets =
        let
          restartOn =
            unit: names:
            lib.genAttrs names (_: {
              restartUnits = [ unit ];
            });
        in
        lib.genAttrs (
          [
            "services/jellyfin/admin-password"
            "services/navidrome/admin-password"
            "services/navidrome/lastfm-api-key"
            "services/navidrome/lastfm-api-secret"
            "services/navidrome/password-encryption-key"
          ]
          ++ map (name: "services/${name}/oidc-client-secret-digest") (lib.attrNames oidcApps)
        ) (_: { })
        // lib.listToAttrs (
          map (name: lib.nameValuePair "services/${name}/api-key" { restartUnits = [ "${name}.service" ]; }) (
            [
              "jellyfin"
              "prowlarr"
              "seerr"
            ]
            ++ lib.attrNames oidcApps
          )
        )
        // {
          "services/jellyfin/ldap-password".restartUnits = [
            "jellyfin-plugins.service"
            "lldap-bootstrap.service"
          ];
          "services/jellyfin/moonbase-webhook-secret".restartUnits = [
            "jellyfin-plugins.service"
            "seerr-notifications.service"
          ];
        }
        // restartOn "jellyfin-plugins.service" [
          "services/jellyfin/mdblist-api-key"
          "services/jellyfin/opensubtitles-password"
          "services/jellyfin/opensubtitles-username"
          "services/jellyfin/subdl-api-key"
          "services/jellyfin/subsource-api-key"
          "services/jellyfin/tmdb-api-key"
        ]
        // restartOn "prowlarr-indexers.service" (
          map (name: "services/prowlarr/indexers/${name}") [
            "althub"
            "drunkenslug"
            "ninjacentral"
            "nzbgeek"
          ]
        )
        // restartOn "sabnzbd.service" (
          [
            "services/sabnzbd/api-key"
            "services/sabnzbd/nzb-key"
          ]
          ++ lib.concatMap (name: [
            "services/sabnzbd/servers/${name}/username"
            "services/sabnzbd/servers/${name}/password"
          ]) usenetServers
        )
        // lib.mapAttrs' (
          name: unit: lib.nameValuePair "services/${name}/smtp-password" { restartUnits = [ unit ]; }
        ) smtpConsumers
        // lib.mapAttrs' (
          name: _:
          lib.nameValuePair "services/${name}/oidc-client-secret" {
            restartUnits = [ "${name}-setup.service" ];
          }
        ) oidcApps;

      sops.templates."navidrome-env" = {
        content =
          let
            secret = name: config.sops.placeholder."services/navidrome/${name}";
          in
          ''
            ND_LASTFM_APIKEY=${secret "lastfm-api-key"}
            ND_LASTFM_SECRET=${secret "lastfm-api-secret"}
            ND_PASSWORDENCRYPTIONKEY=${secret "password-encryption-key"}
          '';
        restartUnits = [ "navidrome.service" ];
      };
    };
}
