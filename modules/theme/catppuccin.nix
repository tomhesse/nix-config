{ inputs, ... }:
{
  flake-file.inputs.catppuccin = {
    url = "github:catppuccin/nix/release-26.11";
  };

  flake.modules.nixos.catppuccin = {
    imports = [ inputs.catppuccin.nixosModules.catppuccin ];

    catppuccin = {
      enable = true;
      autoEnable = true;
      cursors.enable = true;
    };

    console.earlySetup = true;
  };

  flake.modules.homeManager.catppuccin = {
    imports = [ inputs.catppuccin.homeModules.catppuccin ];

    home.pointerCursor.enable = true;

    catppuccin = {
      enable = true;
      autoEnable = true;
      cursors.enable = true;
      tmux.extraConfig = ''
        set -g @catppuccin_window_status_style "rounded"
        set -g @catppuccin_window_text " #{=/25/…:pane_title}"
        set -g @catppuccin_window_current_text " #{=/25/…:pane_title}"
        set -g @catppuccin_date_time_text " %H:%M"
      '';
    };
  };
}
