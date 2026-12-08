{ config, lib, pkgs, ... }:

let
  qsLock = pkgs.writeShellScriptBin "qs-lock" ''
    set -euo pipefail
    if ${pkgs.procps}/bin/pgrep -u "$USER" -f "quickshell-lock" >/dev/null 2>&1; then
      exit 0
    fi
    exec ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell-lock"
  '';

  tesseractPolEng = pkgs.tesseract.override {
    enableLanguages = [
      "eng"
      "pol"
      "osd"
    ];
  };

  ocrScreenshot = pkgs.writeShellScriptBin "ocr-screenshot" ''
    set -euo pipefail
    IMG=$(${pkgs.coreutils}/bin/mktemp --suffix=.png)
    trap 'rm -f "$IMG"' EXIT

    if ! ${pkgs.hyprshot}/bin/hyprshot -m region --raw > "$IMG" 2>/dev/null || [ ! -s "$IMG" ]; then
      exit 0
    fi

    TEXT=$(${tesseractPolEng}/bin/tesseract "$IMG" stdout -l pol+eng --psm 6 2>/dev/null \
      | ${pkgs.gnused}/bin/sed -e 's/[[:space:]]*$//' \
      | ${pkgs.gawk}/bin/awk 'NF { p = 1 } p' \
      || true)

    if [ -z "$TEXT" ]; then
      ${pkgs.libnotify}/bin/notify-send -t 2500 -i edit-find-symbolic "OCR" "No text detected"
      exit 0
    fi

    printf '%s' "$TEXT" | ${pkgs.wl-clipboard}/bin/wl-copy
    PREVIEW=$(printf '%s' "$TEXT" | ${pkgs.coreutils}/bin/tr '\n' ' ' | ${pkgs.coreutils}/bin/cut -c1-120)
    ${pkgs.libnotify}/bin/notify-send -t 3000 -i edit-copy-symbolic "OCR copied to clipboard" "$PREVIEW"
  '';

  screenRecord = pkgs.writeShellScriptBin "screen-record" ''
    set -euo pipefail
    PIDFILE="''${XDG_RUNTIME_DIR:-/tmp}/wf-recorder.pid"
    PATHFILE="''${XDG_RUNTIME_DIR:-/tmp}/wf-recorder.path"

    if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
      kill -INT "$(cat "$PIDFILE")" 2>/dev/null || true
      rm -f "$PIDFILE"
      ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell setRecording false >/dev/null 2>&1 || true
      if [ -f "$PATHFILE" ]; then
        OUT=$(cat "$PATHFILE")
        rm -f "$PATHFILE"
        printf '%s' "$OUT" | ${pkgs.wl-clipboard}/bin/wl-copy
        ${pkgs.libnotify}/bin/notify-send -t 4000 -i media-playback-stop-symbolic "Recording saved" "$OUT"
      fi
      exit 0
    fi

    MODE="''${1:-region}"
    AUDIO_FLAG="''${2:-audio}"
    OUTDIR="$HOME/Videos/Recordings"
    mkdir -p "$OUTDIR"
    OUT="$OUTDIR/rec-$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S).mp4"

    ARGS=()
    if [ "$MODE" = "screen" ]; then
      MON=$(${pkgs.hyprland}/bin/hyprctl monitors -j | ${pkgs.jq}/bin/jq -r '.[] | select(.focused) | .name' | head -n 1)
      if [ -n "$MON" ]; then
        ARGS+=(-o "$MON")
      fi
    else
      GEOM=$(${pkgs.slurp}/bin/slurp 2>/dev/null || true)
      [ -z "$GEOM" ] && exit 0
      ARGS+=(-g "$GEOM")
    fi

    if [ "$AUDIO_FLAG" != "--no-audio" ]; then
      SINK=$(${pkgs.pulseaudio}/bin/pactl get-default-sink 2>/dev/null || true)
      if [ -n "$SINK" ]; then
        ARGS+=(--audio="''${SINK}.monitor")
      fi
    fi

    printf '%s' "$OUT" > "$PATHFILE"
    ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell setRecording true >/dev/null 2>&1 || true
    ${pkgs.libnotify}/bin/notify-send -t 2500 -i media-record-symbolic "Recording started" "$(basename "$OUT")"
    (
      ${pkgs.wf-recorder}/bin/wf-recorder "''${ARGS[@]}" -f "$OUT" >/dev/null 2>&1 &
      REC_PID=$!
      printf '%s' "$REC_PID" > "$PIDFILE"
      wait "$REC_PID" || true
      rm -f "$PIDFILE"
      ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell setRecording false >/dev/null 2>&1 || true
    ) &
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
in
{
  home.packages = [
    qsLock
    osdControl
    ocrScreenshot
    screenRecord
    tesseractPolEng
  ];

  home.sessionVariables = {
    QT_WAYLAND_DISABLE_WINDOWDECORATION = 1;
    TESSDATA_PREFIX = "${tesseractPolEng}/share/tessdata";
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

    "hypr/hyprsunset.conf".text = ''
      max-gamma = 150

      profile {
          time = 7:00
          identity = true
      }

      profile {
          time = 21:00
          temperature = 5000
      }
    '';

    "quickshell" = {
      source = ../config/quickshell;
      recursive = true;
    };

    "quickshell-lock/shell.qml".source =
      ../config/quickshell-lock/shell.qml;

    "kitty/kitty.conf".source =
      ../config/kitty/kitty.conf;

    "xdg-terminals.list".text = ''
      kitty.desktop
    '';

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
