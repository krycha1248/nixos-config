{ config, lib, pkgs, ... }:

let
  qsLock = pkgs.writeShellScriptBin "qs-lock" ''
    set -euo pipefail
    if ${pkgs.procps}/bin/pgrep -u "$USER" -f "quickshell-lock" >/dev/null 2>&1; then
      exit 0
    fi
    exec ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell-lock"
  '';

  osdControl = pkgs.writeShellScriptBin "osd-control" ''
    set -euo pipefail

    case "''${1:-}" in
      brightness-up)
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight set 5%+ >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | cut -d, -f4 | tr -d '%')
        ${pkgs.libnotify}/bin/notify-send \
          -t 2000 \
          -i display-brightness-symbolic \
          -h string:x-canonical-private-synchronous:brightness \
          -h "int:value:$PCT" \
          "Brightness" "''${PCT}%"
        ;;

      brightness-down)
        # Keep minimum 5% so holding BrightnessDown never turns the display too dark.
        MAX=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight max)
        MIN=$(( MAX * 5 / 100 ))
        [ "$MIN" -lt 1 ] && MIN=1
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight --min-value="$MIN" set 5%- >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | cut -d, -f4 | tr -d '%')
        ${pkgs.libnotify}/bin/notify-send \
          -t 2000 \
          -i display-brightness-symbolic \
          -h string:x-canonical-private-synchronous:brightness \
          -h "int:value:$PCT" \
          "Brightness" "''${PCT}%"
        ;;

      volume-up|volume-down|volume-mute)
        case "$1" in
          volume-up)
            ${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ 0
            ${pkgs.wireplumber}/bin/wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
            ;;
          volume-down)
            ${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
            ;;
          volume-mute)
            ${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
            ;;
        esac

        OUT=$(${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SINK@)
        PCT=$(printf '%s\n' "$OUT" | ${pkgs.gawk}/bin/awk '{printf "%.0f", $2 * 100}')

        if printf '%s\n' "$OUT" | ${pkgs.gnugrep}/bin/grep -q 'MUTED'; then
          ${pkgs.libnotify}/bin/notify-send \
            -t 2000 \
            -i audio-volume-muted-symbolic \
            -h string:x-canonical-private-synchronous:volume \
            -h int:value:0 \
            "Volume" "Muted"
        else
          if [ "$PCT" -eq 0 ]; then
            ICON="audio-volume-muted-symbolic"
          elif [ "$PCT" -le 33 ]; then
            ICON="audio-volume-low-symbolic"
          elif [ "$PCT" -le 66 ]; then
            ICON="audio-volume-medium-symbolic"
          else
            ICON="audio-volume-high-symbolic"
          fi
          ${pkgs.libnotify}/bin/notify-send \
            -t 2000 \
            -i "$ICON" \
            -h string:x-canonical-private-synchronous:volume \
            -h "int:value:$PCT" \
            "Volume" "''${PCT}%"
        fi
        ;;

      mic-mute)
        ${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        OUT=$(${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SOURCE@)
        if printf '%s\n' "$OUT" | ${pkgs.gnugrep}/bin/grep -q 'MUTED'; then
          ${pkgs.libnotify}/bin/notify-send \
            -t 2000 \
            -i microphone-sensitivity-muted-symbolic \
            -h string:x-canonical-private-synchronous:mic \
            "Microphone" "Muted"
        else
          ${pkgs.libnotify}/bin/notify-send \
            -t 2000 \
            -i microphone-sensitivity-high-symbolic \
            -h string:x-canonical-private-synchronous:mic \
            "Microphone" "Active"
        fi
        ;;
    esac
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
    osdControl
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

    "quickshell" = {
      source = ../config/quickshell;
      recursive = true;
    };

    "quickshell-lock/shell.qml".source =
      ../config/quickshell-lock/shell.qml;

    "wlogout".source =
      wlogoutConfigDir;

    "fuzzel/fuzzel.ini".source =
      ../config/fuzzel/fuzzel.ini;

    "foot/foot.ini".source =
      ../config/foot/foot.ini;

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
      HYPR_SIG="''${HYPRLAND_INSTANCE_SIGNATURE:-}"
      if [ -z "$HYPR_SIG" ]; then
        HYPR_DIR="/run/user/$(${pkgs.coreutils}/bin/id -u)/hypr"
        if [ -d "$HYPR_DIR" ]; then
          for d in "$HYPR_DIR"/*; do
            if [ -S "$d/.socket.sock" ]; then
              HYPR_SIG="$(${pkgs.coreutils}/bin/basename "$d")"
              break
            fi
          done
        fi
      fi
      if [ -n "$HYPR_SIG" ]; then
        HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" ${pkgs.hyprland}/bin/hyprctl reload >/dev/null 2>&1 || true
      fi
    '';
}
