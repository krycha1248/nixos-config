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

    list_external_ddc_buses() {
      local conn name status ddc_target bus edid_sig
      for conn in /sys/class/drm/card*-*; do
        [ -d "$conn" ] || continue
        name=$(${pkgs.coreutils}/bin/basename "$conn")
        name="''${name#card*-}"
        case "$name" in
          eDP-*|LVDS-*) continue ;;
        esac
        status=$(${pkgs.coreutils}/bin/cat "$conn/status" 2>/dev/null || true)
        [ "$status" = "connected" ] || continue

        bus=""
        if [ -e "$conn/ddc" ]; then
          ddc_target=$(${pkgs.coreutils}/bin/basename "$(${pkgs.coreutils}/bin/readlink -f "$conn/ddc")")
          if [ "''${ddc_target#i2c-}" != "$ddc_target" ]; then
            bus="''${ddc_target#i2c-}"
          fi
        fi
        if [ -z "$bus" ]; then
          for ddc_target in "$conn"/i2c-*; do
            [ -e "$ddc_target" ] || continue
            ddc_target=$(${pkgs.coreutils}/bin/basename "$ddc_target")
            if [ "''${ddc_target#i2c-}" != "$ddc_target" ]; then
              bus="''${ddc_target#i2c-}"
              break
            fi
          done
        fi

        if [ -n "$bus" ] && [ -r "/dev/i2c-$bus" ] && [ -w "/dev/i2c-$bus" ]; then
          edid_sig="none"
          if [ -r "$conn/edid" ]; then
            edid_sig=$(${pkgs.coreutils}/bin/cksum "$conn/edid" 2>/dev/null | ${pkgs.gawk}/bin/awk '{print $1 "-" $2}' || echo "none")
          fi
          printf '%s %s\n' "$bus" "$edid_sig"
        fi
      done
    }

    sync_external_brightness() {
      local pct="$1"
      local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness"
      local bus edid_sig
      while read -r bus edid_sig; do
        [ -n "$bus" ] || continue
        ${pkgs.coreutils}/bin/mkdir -p "$state_dir"

        local key="bus-''${bus}-''${edid_sig}"
        local target_file="$state_dir/''${key}.target"
        local tmp_file="$state_dir/''${key}.target.$$"
        local max_file="$state_dir/''${key}.max"
        local unsup_file="$state_dir/''${key}.unsupported"
        local worker_lock="$state_dir/bus-''${bus}.worker.lock"

        # Skip displays that recently failed DDC/CI probe (e.g. HDMI projector) for 60s.
        # Keyed by bus + EDID checksum so swapping monitors on the same port probes immediately.
        if [ -f "$unsup_file" ]; then
          local now mtime
          now=$(${pkgs.coreutils}/bin/date +%s)
          mtime=$(${pkgs.coreutils}/bin/stat -c %Y "$unsup_file" 2>/dev/null || echo 0)
          if [ $(( now - mtime )) -lt 60 ]; then
            continue
          fi
          ${pkgs.coreutils}/bin/rm -f "$unsup_file"
        fi

        # Atomic target write so concurrent calls never leave a partial/empty target file.
        printf '%s' "$pct" > "$tmp_file"
        ${pkgs.coreutils}/bin/mv -f "$tmp_file" "$target_file"

        (
          exec 9>"$worker_lock"
          ${pkgs.util-linux}/bin/flock -n 9 || exit 0

          # Probe VCP 0x10 max value once per connected display to verify DDC/CI support.
          if [ ! -f "$max_file" ]; then
            vcp_out=$(${pkgs.coreutils}/bin/timeout 2 ${pkgs.ddcutil}/bin/ddcutil --bus "$bus" --sleep-multiplier 0.1 --brief getvcp 10 2>/dev/null || true)
            read -r vcp_tag vcp_code vcp_type _ max_raw <<< "$vcp_out"
            if [ "$vcp_tag" != "VCP" ] || [ "$vcp_code" != "10" ] || [ "$vcp_type" != "C" ] || ! [[ "$max_raw" =~ ^[1-9][0-9]*$ ]]; then
              : > "$unsup_file"
              ${pkgs.coreutils}/bin/rm -f "$target_file"
              exit 0
            fi
            printf '%s' "$max_raw" > "$max_file"
          fi

          applied=""
          while true; do
            target=$(${pkgs.coreutils}/bin/cat "$target_file" 2>/dev/null || true)
            [ -z "$target" ] && break
            if [ "$target" = "$applied" ]; then
              # Brief settle check before releasing the lock to catch a trailing write.
              ${pkgs.coreutils}/bin/sleep 0.03
              target=$(${pkgs.coreutils}/bin/cat "$target_file" 2>/dev/null || true)
              [ -z "$target" ] || [ "$target" = "$applied" ] && break
            fi
            ${pkgs.coreutils}/bin/sleep 0.05
            target=$(${pkgs.coreutils}/bin/cat "$target_file" 2>/dev/null || true)
            [ -z "$target" ] && break
            max_v=$(${pkgs.coreutils}/bin/cat "$max_file" 2>/dev/null || echo 100)
            [[ "$max_v" =~ ^[1-9][0-9]*$ ]] || max_v=100
            raw=$(( (target * max_v + 50) / 100 ))
            if ${pkgs.coreutils}/bin/timeout 3 ${pkgs.ddcutil}/bin/ddcutil --bus "$bus" --noverify --sleep-multiplier 0.1 setvcp 10 "$raw" >/dev/null 2>&1; then
              applied="$target"
            else
              ${pkgs.coreutils}/bin/rm -f "$max_file" "$target_file"
              break
            fi
          done
        ) >/dev/null 2>&1 &
      done < <(list_external_ddc_buses)
    }

    case "''${1:-}" in
      brightness-set)
        RAW_PCT="''${2:-}"
        [[ "$RAW_PCT" =~ ^[0-9]+$ ]] || exit 1
        PCT="$RAW_PCT"
        [ "$PCT" -lt 5 ] && PCT=5
        [ "$PCT" -gt 100 ] && PCT=100
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight set "''${PCT}%" >/dev/null 2>&1 || true
        sync_external_brightness "$PCT"
        ;;

      brightness-up)
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight set 5%+ >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | cut -d, -f4 | tr -d '%')
        sync_external_brightness "$PCT"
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
        sync_external_brightness "$PCT"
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

    "hypr/hyprsunset.conf".source =
      ../config/hypr/hyprsunset.conf;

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
