{
  flake.modules.nixos.noctalia-greeter = {
    services.displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        appearance = {
          scheme = "Catppuccin";
          scheme_selector_position = "hidden";
        };
        keyboard.layout = "eu";
      };
    };

    environment.persistence."/persistent".directories = [ "/var/lib/noctalia-greeter" ];
  };
}
