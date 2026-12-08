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

    # Hyprland
    hypridle
    hyprpaper
    hyprsunset
    hyprmoncfg
    brightnessctl

    # Terminal
    kitty
  ];
}
