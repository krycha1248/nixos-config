{ pkgs, unstable, lib, ... }:

{
  home.packages = with pkgs; [
    google-chrome
    vscode
    thunderbird
    teams-for-linux
    libreoffice
    unstable.discord
    gimp
    winbox
    (kodi-wayland.withPackages (kodiPkgs: with kodiPkgs; [
      inputstream-adaptive
    ]))
    simple-scan
    onlyoffice-desktopeditors
    gimagereader
    system-config-printer
    bitwarden-desktop
    filezilla

    veracrypt
    openjdk21
    arduino-ide
    texstudio
    (texlive.withPackages (ps: with ps; [
      scheme-medium
      collection-langpolish
      collection-latexextra
      collection-fontsrecommended
      newtx
      fontaxes
      biber
    ]))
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

  programs.zathura = {
    enable = true;
    options = {
      selection-clipboard = "clipboard";
      recolor = false;
      recolor-keephue = true;
      adjust-open = "width";
      scroll-step = 60;
    };
    mappings = {
      "<C-r>" = "recolor";
    };
  };
}
