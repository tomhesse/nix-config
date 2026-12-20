{ self, ... }:
{
  flake.modules.homeManager.calendar =
    { config, lib, ... }:
    let
      inherit (lib) attrValues mapAttrs;

      server = "https://dav.mailbox.org/caldav/";
      user = "contact@tomhesse.xyz";

      palette =
        (lib.importJSON "${config.catppuccin.sources.palette}/palette.json")
        .${config.catppuccin.flavor}.colors;

      calendars = {
        Personal = {
          id = "Y2FsOi8vMC8zMQ";
          color = "blue";
          primary = true;
        };
        Festivals = {
          id = "Y2FsOi8vMC80NQ";
          color = "green";
        };
        Concerts = {
          id = "Y2FsOi8vMC80Mw";
          color = "overlay2";
        };
        Parties = {
          id = "Y2FsOi8vMC80NA";
          color = "red";
        };
        Work = {
          id = "Y2FsOi8vMC80Nw";
          color = "peach";
        };
      };
    in
    {
      imports = [
        self.modules.homeManager.noctalia
        self.modules.homeManager.sops
      ];

      programs.noctalia.settings.calendar = {
        enabled = true;
        account.mailbox = {
          type = "caldav";
          name = "mailbox.org";
          provider = "custom";
          server_url = server;
          username = user;
          calendars = map (c: c.id) (attrValues calendars);
          credential_source = "file";
          password_file = config.sops.secrets."services/mailbox/noctalia".path;
        };
      };

      accounts.calendar.accounts = mapAttrs (_: c: {
        primary = c.primary or false;
        remote = {
          type = "caldav";
          url = "${server}${c.id}/";
          userName = user;
        };
        thunderbird = {
          inherit (config.programs.thunderbird) enable;
          color = palette.${c.color}.hex;
        };
      }) calendars;

      sops.secrets."services/mailbox/noctalia" = { };
    };
}
