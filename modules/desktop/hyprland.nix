{
  pkgs,
  ...
}:
let
  cursorTheme = "catppuccin-mocha-dark-cursors";
  # Midpoint between 18 (24px) and 24 (32px) in KWin's SVG cursor renderer:
  # 32 * (21 / 24) = 28px exact integer size, matching Hyprland's visual cursor size.
  cursorSize = 21;

  sddmKcmInputRc = pkgs.writeText "sddm-kcminputrc" ''
    [Mouse]
    cursorTheme=${cursorTheme}
    cursorSize=${toString cursorSize}
  '';

  wallpapersDir = ../../home/config/wallpapers;
  wallpaperFiles = builtins.sort builtins.lessThan (
    builtins.filter
      (f: builtins.match ".*\\.(jpg|jpeg|png|webp|JPG|JPEG|PNG|WEBP)" f != null)
      (builtins.attrNames (builtins.readDir wallpapersDir))
  );
  sddmWallpaperSrc =
    if builtins.pathExists (wallpapersDir + "/wallpaper4.jpg")
    then wallpapersDir + "/wallpaper4.jpg"
    else wallpapersDir + "/${builtins.head wallpaperFiles}";

  # Pre-scale, blur, and dim the login wallpaper
  sddmWallpaper = pkgs.runCommand "sddm-wallpaper.jpg" {
    nativeBuildInputs = [ pkgs.imagemagick ];
  } ''
    magick ${sddmWallpaperSrc} \
      -resize 1920x1080^ -gravity center -extent 1920x1080 \
      -blur 0x12 -modulate 82,100,100 -brightness-contrast 0x-6 \
      -quality 90 $out
  '';

  sddmMetadata = pkgs.writeText "sddm-minimal-metadata.desktop" ''
    [SddmGreeterTheme]
    Name=Minimal
    Description=Minimal neutral frosted-glass SDDM theme
    Type=sddm-theme
    Version=1.0
    MainScript=Main.qml
    ConfigFile=theme.conf
    Theme-Id=minimal
    Theme-API=2.0
    QtVersion=6
  '';

  sddmThemeConf = pkgs.writeText "sddm-minimal-theme.conf" ''
    [General]
    Background=${sddmWallpaper}
  '';

  sddmTheme = pkgs.runCommand "sddm-minimal-theme" { } ''
    themeDir="$out/share/sddm/themes/minimal"
    mkdir -p "$themeDir"
    cp ${sddmMetadata} "$themeDir/metadata.desktop"
    cp ${sddmThemeConf} "$themeDir/theme.conf"
    cp ${./sddm/Main.qml} "$themeDir/Main.qml"
  '';
in
{
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  security.pam.services.quickshell-lock = { };

  services.gnome.gnome-keyring.enable = true;
  # Disable GCR's ssh-agent wrapper so it does not overwrite SSH_AUTH_SOCK
  # (/run/user/<uid>/gcr/ssh) and hijack Bitwarden's SSH agent in GUI apps (e.g. VS Code).
  services.gnome.gcr-ssh-agent.enable = false;
  security.pam.services.sddm.enableGnomeKeyring = true;

  xdg.portal = {
    enable = true;
    # Route xdg-open through xdg-desktop-portal so apps launched from wrapped
    # browsers/Electron apps (e.g. Chrome -> Thunderbird via mailto:) do not
    # inherit a polluted LD_LIBRARY_PATH (such as Chrome's older libnss3.so).
    xdgOpenUsePortal = true;

    extraPortals = with pkgs; [
      xdg-desktop-portal-hyprland
      xdg-desktop-portal-gtk
    ];

    config = {
      common.default = [ "gtk" ];
      hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      };
    };
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_SCALE_FACTOR_ROUNDING_POLICY = "PassThrough";
    UWSM_SILENT_START = "2";
  };

  # Provide Polish XKB layout for SDDM (kwin_wayland --locale1) without enabling X11.
  services.xserver.xkb.layout = "pl";

  services.displayManager = {
    defaultSession = "hyprland-uwsm";

    sddm = {
      enable = true;
      wayland = {
        enable = true;
        compositor = "kwin";
      };
      autoNumlock = true;
      theme = "minimal";
      extraPackages = [
        sddmTheme
      ];
      settings = {
        General = {
          GreeterEnvironment = "QT_WAYLAND_SHELL_INTEGRATION=layer-shell,XCURSOR_THEME=${cursorTheme},XCURSOR_SIZE=${toString cursorSize},XCURSOR_PATH=/run/current-system/sw/share/icons";
        };
        Theme = {
          CursorTheme = cursorTheme;
          CursorSize = cursorSize;
        };
      };
    };
  };

  systemd.services.display-manager.environment = {
    XCURSOR_THEME = cursorTheme;
    XCURSOR_SIZE = toString cursorSize;
    XCURSOR_PATH = "/run/current-system/sw/share/icons";
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/sddm/.config 0755 sddm sddm -"
    "L+ /var/lib/sddm/.config/kcminputrc - - - - ${sddmKcmInputRc}"
  ];

  environment.systemPackages = [
    sddmTheme
    pkgs.catppuccin-cursors.mochaDark
  ];

  fonts.packages = [
    pkgs.inter
    pkgs.nerd-fonts.code-new-roman
    pkgs.nerd-fonts.jetbrains-mono
  ];
}
