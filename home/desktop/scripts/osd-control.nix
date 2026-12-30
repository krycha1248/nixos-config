{ pkgs }:

pkgs.writeShellScriptBin "osd-control" ''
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

  has_backlight() {
    [ -n "$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m 2>/dev/null || true)" ]
  }

  write_desktop_pct() {
    local pct="$1"
    local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness"
    local pct_file="$state_dir/desktop.pct"
    local tmp_file="$pct_file.$$"
    ${pkgs.coreutils}/bin/mkdir -p "$state_dir"
    printf '%s' "$pct" > "$tmp_file"
    ${pkgs.coreutils}/bin/mv -f "$tmp_file" "$pct_file"
  }

  step_external_only_brightness() {
    local delta="$1"
    local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness"
    local pct_file="$state_dir/desktop.pct"
    ${pkgs.coreutils}/bin/mkdir -p "$state_dir"
    local cur
    cur=$(${pkgs.coreutils}/bin/cat "$pct_file" 2>/dev/null || echo 50)
    [[ "$cur" =~ ^[0-9]+$ ]] || cur=50
    local next=$(( cur + delta ))
    [ "$next" -lt 5 ] && next=5
    [ "$next" -gt 100 ] && next=100
    write_desktop_pct "$next"
    printf '%s' "$next"
  }

  case "''${1:-}" in
    brightness-set)
      RAW_PCT="''${2:-}"
      [[ "$RAW_PCT" =~ ^[0-9]+$ ]] || exit 1
      PCT="$RAW_PCT"
      [ "$PCT" -lt 5 ] && PCT=5
      [ "$PCT" -gt 100 ] && PCT=100
      if has_backlight; then
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight set "''${PCT}%" >/dev/null 2>&1 || true
      else
        write_desktop_pct "$PCT"
      fi
      sync_external_brightness "$PCT"
      ;;

    brightness-up)
      if has_backlight; then
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight set 5%+ >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | ${pkgs.coreutils}/bin/head -n 1 | ${pkgs.coreutils}/bin/cut -d, -f4 | ${pkgs.coreutils}/bin/tr -d '%')
      else
        PCT=$(step_external_only_brightness 5)
      fi
      sync_external_brightness "$PCT"
      ${pkgs.libnotify}/bin/notify-send \
        -t 2000 \
        -i display-brightness-symbolic \
        -h string:x-canonical-private-synchronous:brightness \
        -h "int:value:$PCT" \
        "Brightness" "''${PCT}%"
      ;;

    brightness-down)
      if has_backlight; then
        # Keep minimum 5% so holding BrightnessDown never turns the display too dark.
        MAX=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight max | ${pkgs.coreutils}/bin/head -n 1)
        MIN=$(( MAX * 5 / 100 ))
        [ "$MIN" -lt 1 ] && MIN=1
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight --min-value="$MIN" set 5%- >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | ${pkgs.coreutils}/bin/head -n 1 | ${pkgs.coreutils}/bin/cut -d, -f4 | ${pkgs.coreutils}/bin/tr -d '%')
      else
        PCT=$(step_external_only_brightness -5)
      fi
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
''
