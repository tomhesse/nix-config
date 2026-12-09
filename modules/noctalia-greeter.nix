{
  flake.modules.nixos.noctalia-greeter =
    { config, lib, ... }:
    let
      inherit (config.catppuccin) sources;
      inherit (config.catppuccin.cursors) accent flavor;
    in
    {
      services.displayManager.noctalia-greeter = {
        enable = true;
        cursorTheme = {
          package = sources.cursors."${flavor}${lib.toSentenceCase accent}";
          name = "catppuccin-${flavor}-${accent}-cursors";
        };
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
