{ pkgs, lib, ... }:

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

    # Tools
    system-config-printer
    bitwarden-desktop
    filezilla
  ];

  # Bitwarden writes a hardcoded /nix/store/... path into ~/.config/autostart/bitwarden.desktop,
  # which goes stale after glibc/Mesa updates and breaks MESA-LOADER (dri_gbm.so), causing
  # Hyprland to abort on DMA-BUF import when opening the window from the tray.
  home.activation.refreshBitwardenAutostart =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      bw_desktop="$HOME/.config/autostart/bitwarden.desktop"
      if [ -f "$bw_desktop" ] && [ ! -L "$bw_desktop" ]; then
        ${pkgs.gnused}/bin/sed -i \
          's|^Exec=.*|Exec=${pkgs.bitwarden-desktop}/bin/bitwarden --autostart|' \
          "$bw_desktop"
      fi
    '';
}
