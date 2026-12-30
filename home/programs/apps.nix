{ pkgs, lib, ... }:

{
  home.packages = with pkgs; [
    # Prevent Chrome from enabling its hidden Linux Battery Saver (30 FPS /
    # reduced animations) when xdg-desktop-portal reports power-saver mode.
    (google-chrome.override {
      commandLineArgs = "--disable-features=BatterySaverModeFollowsSystemPowerSaver";
    })
    vscode
    thunderbird
    teams-for-linux
    libreoffice-stable
    discord
    telegram-desktop
    gimp
    winbox
    (kodi-wayland.withPackages (kodiPkgs: with kodiPkgs; [
      inputstream-adaptive
    ]))
    simple-scan
    onlyoffice-desktopeditors
    gimagereader
    system-config-printer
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
      if [ ! -v DRY_RUN ]; then
        bw_desktop="$HOME/.config/autostart/bitwarden.desktop"
        if [ -f "$bw_desktop" ] && [ ! -L "$bw_desktop" ]; then
          ${pkgs.gnused}/bin/sed -i \
            's|^Exec=.*|Exec=/run/current-system/sw/bin/bitwarden --autostart|' \
            "$bw_desktop"
        fi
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
