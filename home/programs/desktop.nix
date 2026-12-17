{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # Wayland
    quickshell
    matugen
    poweralertd
    hyprshot
    swappy
    slurp
    wf-recorder
    cliphist
    wl-clip-persist
    hyprpicker
    libnotify
    playerctl
    sound-theme-freedesktop
    wayland-utils
    wl-clipboard
    udiskie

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
