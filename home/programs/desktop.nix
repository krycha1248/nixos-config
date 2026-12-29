{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # Wayland
    quickshell
    matugen
    poweralertd
    cliphist
    wl-clip-persist
    hyprpicker
    libnotify
    playerctl
    sound-theme-freedesktop
    wayland-utils
    wl-clipboard
    udiskie
    jq

    # Hyprland
    hypridle
    hyprpaper
    hyprsunset
    hyprmoncfg
    brightnessctl
    ddcutil

    # Terminal
    kitty
  ];
}
