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
    hyprlock
    hyprpaper
    hyprmoncfg
    brightnessctl

    # Terminal
    foot

    # Fonts
    nerd-fonts.jetbrains-mono
    nerd-fonts.code-new-roman
    inter

    # Tools
    system-config-printer
    bitwarden-desktop
    filezilla
  ];
}
