{ config, lib, pkgs, ... }:

let
  qsLock = pkgs.writeShellScriptBin "qs-lock" ''
    set -euo pipefail
    if ${pkgs.procps}/bin/pgrep -u "$USER" -f "quickshell-lock" >/dev/null 2>&1; then
      exit 0
    fi
    exec ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell-lock"
  '';

  waybarConfigDir = pkgs.runCommand "waybar-config" { } ''
    mkdir -p $out
    sed "s|__WAYBAR_CLOCK_JSON__|${config.home.homeDirectory}/.cache/matugen/waybar-clock.jsonc|g" \
      ${../config/waybar/config.jsonc} > $out/config.jsonc
    {
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/waybar.css");'
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/waybar-contrast.css");'
      cat ${../config/waybar/style.css}
    } > $out/style.css
  '';

  wlogoutConfigDir = pkgs.runCommand "wlogout-config" { } ''
    mkdir -p $out
    cp ${../config/wlogout/layout} $out/layout
    cp -r ${../config/wlogout/icons} $out/icons
    {
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/wlogout.css");'
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/wlogout-icons.css");'
      cat ${../config/wlogout/style.css}
    } > $out/style.css
  '';
in
{
  home.packages = [
    qsLock
  ];

  home.sessionVariables = {
    QT_WAYLAND_DISABLE_WINDOWDECORATION = 1;
  };

  # ------------------------------------------------------------
  # XDG config files
  # ------------------------------------------------------------

  xdg.configFile = {
    "uwsm/env".source =
      "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh";

    "hypr/hypridle.conf".source =
      ../config/hypr/hypridle.conf;

    "hypr/hyprland.lua".source =
      ../config/hypr/hyprland.lua;

    "hypr/hyprpaper.conf".source =
      ../config/hypr/hyprpaper.conf;

    "quickshell/shell.qml".source =
      ../config/quickshell/shell.qml;

    "quickshell-lock/shell.qml".source =
      ../config/quickshell-lock/shell.qml;

    "wlogout".source =
      wlogoutConfigDir;

    "waybar".source =
      waybarConfigDir;

    "fuzzel/fuzzel.ini".source =
      ../config/fuzzel/fuzzel.ini;

    "foot/foot.ini".source =
      ../config/foot/foot.ini;

    "mako/config".source =
      ../config/mako/config;

    "Thunar/uca.xml" = {
      source = ../config/Thunar/uca.xml;
      force = true;
    };
  };

  # ------------------------------------------------------------
  # Hyprland reload on switch
  # ------------------------------------------------------------

  home.activation.reloadHyprland =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        ${pkgs.hyprland}/bin/hyprctl reload || true
        ${pkgs.procps}/bin/pkill -SIGUSR2 waybar 2>/dev/null || true
        ${pkgs.mako}/bin/makoctl reload 2>/dev/null || true
      fi
    '';
}
