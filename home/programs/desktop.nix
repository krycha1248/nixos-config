{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # Wayland
    quickshell
    matugen
    poweralertd
    fuzzel
    waybar
    mako
    hyprshot
    swappy
    libnotify
    playerctl
    wlogout
    sound-theme-freedesktop

    # Hyprland
    hypridle
    hyprpaper
    hyprmoncfg
    brightnessctl

    # Terminal
    foot

    # Tools
    system-config-printer
    bitwarden-desktop
    filezilla
  ];
}
