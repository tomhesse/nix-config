{
  configurations.nixos.tyr.module = {
    services.restic.backups.offsite = {
      exclude = [
        "**/steamapps/common"
        "**/steamapps/shadercache"
      ];

      timerConfig.OnCalendar = "22:00";
    };

    restic.offsite.user = "u591202-sub2";
  };
}
