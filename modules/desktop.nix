{ self, ... }:
{
  flake.modules.nixos.desktop = {
    imports = [
      self.modules.nixos.base
      self.modules.nixos.bluetooth
      self.modules.nixos.firefox
      self.modules.nixos.gnome-keyring
      self.modules.nixos.limine
      self.modules.nixos.monitors
      self.modules.nixos.nautilus
      self.modules.nixos.networkmanager
      self.modules.nixos.niri
      self.modules.nixos.noctalia
      self.modules.nixos.noctalia-greeter
      self.modules.nixos.pipewire
      self.modules.nixos.plymouth
      self.modules.nixos.steam
      self.modules.nixos.swaylock
      self.modules.nixos.swayosd
      self.modules.nixos.thunderbird
      self.modules.nixos.trash
      self.modules.nixos.umbriel
      self.modules.nixos.xdg-desktop-portal
      self.modules.nixos.yubikey
      self.modules.nixos.zen-kernel
    ];

  };

  flake.modules.homeManager.desktop = {
    imports = [
      self.modules.homeManager.cli
      self.modules.homeManager.claude
      self.modules.homeManager.cliphist
      self.modules.homeManager.editorconfig
      self.modules.homeManager.feishin
      self.modules.homeManager.firefox
      self.modules.homeManager.fish
      self.modules.homeManager.fonts
      self.modules.homeManager.github
      self.modules.homeManager.gpg
      self.modules.homeManager.gnome-keyring
      self.modules.homeManager.gtk
      self.modules.homeManager.imv
      self.modules.homeManager.jellyfin-desktop
      self.modules.homeManager.kitty
      self.modules.homeManager.mpv
      self.modules.homeManager.nh
      self.modules.homeManager.niri
      self.modules.homeManager.nix-ide
      self.modules.homeManager.noctalia
      self.modules.homeManager.obsidian
      self.modules.homeManager.opentofu
      self.modules.homeManager.pipewire
      self.modules.homeManager.playerctld
      self.modules.homeManager.rofi
      self.modules.homeManager.steam
      self.modules.homeManager.swayidle
      self.modules.homeManager.swaync
      self.modules.homeManager.swayosd
      self.modules.homeManager.swaylock
      self.modules.homeManager.thunderbird
      self.modules.homeManager.trash
      self.modules.homeManager.umbriel
      self.modules.homeManager.utilities
      self.modules.homeManager.vesktop
      self.modules.homeManager.vscodium
      self.modules.homeManager.wallpaper
      self.modules.homeManager.waybar
      self.modules.homeManager.wleave
      self.modules.homeManager.wlsunset
      self.modules.homeManager.xdg-autostart
      self.modules.homeManager.xdg-user-dirs
      self.modules.homeManager.zathura
    ];
  };
}
