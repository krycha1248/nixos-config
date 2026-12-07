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
          -t 1500 \
          -i display-brightness \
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
          -t 1500 \
          -i display-brightness \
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
            -t 1500 \
            -i audio-volume-muted \
            -h string:x-canonical-private-synchronous:volume \
            -h int:value:0 \
            "Volume" "Muted"
        else
          if [ "$PCT" -eq 0 ]; then
            ICON="audio-volume-muted"
          elif [ "$PCT" -le 33 ]; then
            ICON="audio-volume-low"
          elif [ "$PCT" -le 66 ]; then
            ICON="audio-volume-medium"
          else
            ICON="audio-volume-high"
          fi
          ${pkgs.libnotify}/bin/notify-send \
            -t 1500 \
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
            -t 1500 \
            -i microphone-sensitivity-muted \
            -h string:x-canonical-private-synchronous:mic \
            "Microphone" "Muted"
        else
          ${pkgs.libnotify}/bin/notify-send \
            -t 1500 \
            -i microphone-sensitivity-high \
            -h string:x-canonical-private-synchronous:mic \
            "Microphone" "Active"
        fi
        ;;
    esac
  '';

  waybarBattery = pkgs.writeShellScriptBin "waybar-battery" ''
    set -euo pipefail

    BAT_DIR=""
    for d in /sys/class/power_supply/BAT*; do
      if [ -d "$d" ]; then
        BAT_DIR="$d"
        break
      fi
    done

    if [ -z "$BAT_DIR" ]; then
      printf '{"text":"","tooltip":"","class":""}\n'
      exit 0
    fi

    CAP=$(cat "$BAT_DIR/capacity" 2>/dev/null || echo 0)
    STATUS=$(cat "$BAT_DIR/status" 2>/dev/null || echo "Unknown")

    PROFILE="unknown"
    if [ -x /run/current-system/sw/bin/tlpctl ]; then
      PROFILE=$(/run/current-system/sw/bin/tlpctl get 2>/dev/null || echo "unknown")
    elif [ -x /run/current-system/sw/bin/powerprofilesctl ]; then
      PROFILE=$(/run/current-system/sw/bin/powerprofilesctl get 2>/dev/null || echo "unknown")
    fi

    case "$PROFILE" in
      performance) PROFILE_LABEL="Performance" ;;
      balanced)    PROFILE_LABEL="Balanced" ;;
      power-saver) PROFILE_LABEL="Power Saver" ;;
      *)           PROFILE_LABEL="$PROFILE" ;;
    esac

    case "$STATUS" in
      Charging)
        ICON="󰂄"
        CLASS="charging"
        STATUS_LABEL="Charging"
        ;;
      Full)
        ICON="󰚥"
        CLASS="plugged"
        STATUS_LABEL="Full"
        ;;
      "Not charging")
        ICON="󰚥"
        CLASS="plugged"
        STATUS_LABEL="Plugged in · charge threshold"
        ;;
      *)
        ICONS=("󰁺" "󰁻" "󰁼" "󰁽" "󰁾" "󰁿" "󰂀" "󰂁" "󰂂" "󰁹")
        IDX=$(( CAP / 10 ))
        [ "$IDX" -gt 9 ] && IDX=9
        [ "$IDX" -lt 0 ] && IDX=0
        ICON="''${ICONS[$IDX]}"
        CLASS=""
        if [ "$CAP" -le 15 ]; then
          CLASS="critical"
        elif [ "$CAP" -le 30 ]; then
          CLASS="warning"
        fi
        STATUS_LABEL="Discharging"
        ;;
    esac

    POWER_W=""
    TIME_LINE=""
    UP_DEV=$(${pkgs.upower}/bin/upower -e 2>/dev/null | ${pkgs.gnugrep}/bin/grep -m1 '/battery_' || true)
    if [ -n "$UP_DEV" ]; then
      UP_INFO=$(${pkgs.upower}/bin/upower -i "$UP_DEV" 2>/dev/null || true)
      RAW_RATE=$(printf '%s\n' "$UP_INFO" | ${pkgs.gawk}/bin/awk -F':' '/energy-rate:/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')
      if [ -n "$RAW_RATE" ]; then
        POWER_W=$(printf '%s\n' "$RAW_RATE" | ${pkgs.gawk}/bin/awk '{if ($1 + 0 >= 0.2) printf "%.1f W", $1}')
      fi
      if [ "$STATUS" = "Discharging" ]; then
        RAW_TIME=$(printf '%s\n' "$UP_INFO" | ${pkgs.gawk}/bin/awk -F':' '/time to empty:/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')
        [ -n "$RAW_TIME" ] && TIME_LINE="Remaining: $RAW_TIME"
      elif [ "$STATUS" = "Charging" ]; then
        RAW_TIME=$(printf '%s\n' "$UP_INFO" | ${pkgs.gawk}/bin/awk -F':' '/time to full:/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')
        [ -n "$RAW_TIME" ] && TIME_LINE="Time to full: $RAW_TIME"
      fi
    fi

    TOOLTIP="Profile: $PROFILE_LABEL"$'\n'"Battery: ''${CAP}% ($STATUS_LABEL)"
    [ -n "$POWER_W" ] && TOOLTIP="$TOOLTIP"$'\n'"Power: $POWER_W"
    [ -n "$TIME_LINE" ] && TOOLTIP="$TOOLTIP"$'\n'"$TIME_LINE"
    TOOLTIP="$TOOLTIP"$'\n'"Click to switch profile"

    ${pkgs.jq}/bin/jq -cn \
      --arg text "$ICON  ''${CAP}%" \
      --arg tooltip "$TOOLTIP" \
      --arg class "$CLASS" \
      '{text: $text, tooltip: $tooltip, class: $class}'
  '';

  waybarPowerProfileCycle = pkgs.writeShellScriptBin "waybar-power-profile-cycle" ''
    set -euo pipefail

    CTL=""
    if [ -x /run/current-system/sw/bin/tlpctl ]; then
      CTL="/run/current-system/sw/bin/tlpctl"
    elif [ -x /run/current-system/sw/bin/powerprofilesctl ]; then
      CTL="/run/current-system/sw/bin/powerprofilesctl"
    else
      exit 1
    fi

    CUR=$("$CTL" get 2>/dev/null || echo "balanced")
    case "$CUR" in
      power-saver) NEXT="balanced";    LABEL="Balanced" ;;
      balanced)    NEXT="performance"; LABEL="Performance" ;;
      *)           NEXT="power-saver"; LABEL="Power Saver" ;;
    esac

    "$CTL" set "$NEXT"
    ${pkgs.procps}/bin/pkill -RTMIN+8 waybar 2>/dev/null || true
    ${pkgs.libnotify}/bin/notify-send \
      -t 2000 \
      -i preferences-system-power \
      -h string:x-canonical-private-synchronous:power-profile \
      "Power Profile" "$LABEL" 2>/dev/null || true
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

  makoConfigFile = pkgs.runCommand "mako-config" { } ''
    {
      echo "icon-path=${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark:${pkgs.papirus-icon-theme}/share/icons/Papirus:${pkgs.hicolor-icon-theme}/share/icons/hicolor"
      cat ${../config/mako/config}
    } > $out
  '';
in
{
  home.packages = [
    qsLock
    osdControl
    waybarBattery
    waybarPowerProfileCycle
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
      makoConfigFile;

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
