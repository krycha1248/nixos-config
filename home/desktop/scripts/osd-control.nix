{ pkgs }:

pkgs.writeShellScriptBin "osd-control" ''
  set -euo pipefail

  list_external_ddc_buses() {
    local conn name status ddc_path ddc_target bus edid_sig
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
        ddc_path=$(${pkgs.coreutils}/bin/readlink -f "$conn/ddc" 2>/dev/null || true)
        if [ -n "$ddc_path" ]; then
          ddc_target=$(${pkgs.coreutils}/bin/basename "$ddc_path")
          if [ "''${ddc_target#i2c-}" != "$ddc_target" ]; then
            bus="''${ddc_target#i2c-}"
          fi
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
    local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness-$(${pkgs.coreutils}/bin/id -u)"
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
      local state_lock="$state_dir/bus-''${bus}.state.lock"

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

      # Serialize target write + worker-running check with worker exit to prevent dropping
      # the final brightness update while the previous worker is releasing its lock.
      local need_worker=0
      exec 8>"$state_lock"
      ${pkgs.util-linux}/bin/flock 8
      printf '%s' "$pct" > "$tmp_file"
      ${pkgs.coreutils}/bin/mv -f "$tmp_file" "$target_file"
      exec 9>"$worker_lock"
      if ${pkgs.util-linux}/bin/flock -n 9; then
        need_worker=1
      fi
      exec 9>&-
      exec 8>&-

      [ "$need_worker" -eq 1 ] || continue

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
            exec 8>"$state_lock"
            ${pkgs.util-linux}/bin/flock 8
            target=$(${pkgs.coreutils}/bin/cat "$target_file" 2>/dev/null || true)
            if [ -z "$target" ] || [ "$target" = "$applied" ]; then
              exec 9>&-
              exec 8>&-
              break
            fi
            exec 8>&-
          fi
          ${pkgs.coreutils}/bin/sleep 0.05
          target=$(${pkgs.coreutils}/bin/cat "$target_file" 2>/dev/null || true)
          [[ "$target" =~ ^[0-9]+$ ]] || break
          max_v=$(${pkgs.coreutils}/bin/cat "$max_file" 2>/dev/null || echo 100)
          [[ "$max_v" =~ ^[1-9][0-9]*$ ]] || max_v=100
          raw=$(( (10#$target * 10#$max_v + 50) / 100 ))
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
    local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness-$(${pkgs.coreutils}/bin/id -u)"
    local pct_file="$state_dir/desktop.pct"
    local tmp_file="$pct_file.$$"
    ${pkgs.coreutils}/bin/mkdir -p "$state_dir"
    printf '%s' "$pct" > "$tmp_file"
    ${pkgs.coreutils}/bin/mv -f "$tmp_file" "$pct_file"
  }

  step_external_only_brightness() {
    local delta="$1"
    local state_dir="''${XDG_RUNTIME_DIR:-/tmp}/ddc-brightness-$(${pkgs.coreutils}/bin/id -u)"
    local pct_file="$state_dir/desktop.pct"
    ${pkgs.coreutils}/bin/mkdir -p "$state_dir"
    local cur
    cur=$(${pkgs.coreutils}/bin/cat "$pct_file" 2>/dev/null || echo 50)
    [[ "$cur" =~ ^[0-9]+$ ]] || cur=50
    local next=$(( 10#$cur + delta ))
    [ "$next" -lt 5 ] && next=5
    [ "$next" -gt 100 ] && next=100
    write_desktop_pct "$next"
    printf '%s' "$next"
  }

  case "''${1:-}" in
    brightness-set)
      RAW_PCT="''${2:-}"
      [[ "$RAW_PCT" =~ ^[0-9]+$ ]] || exit 1
      PCT=$(( 10#$RAW_PCT ))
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
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | ${pkgs.gawk}/bin/awk -F, 'NR==1 { gsub(/%/, "", $4); print $4 }')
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
        MAX=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight max | ${pkgs.gawk}/bin/awk 'NR==1 { print }')
        MIN=$(( MAX * 5 / 100 ))
        [ "$MIN" -lt 1 ] && MIN=1
        ${pkgs.brightnessctl}/bin/brightnessctl -c backlight --min-value="$MIN" set 5%- >/dev/null
        PCT=$(${pkgs.brightnessctl}/bin/brightnessctl -c backlight -m | ${pkgs.gawk}/bin/awk -F, 'NR==1 { gsub(/%/, "", $4); print $4 }')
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

    *)
      echo "Usage: osd-control {brightness-set <pct>|brightness-up|brightness-down|volume-up|volume-down|volume-mute|mic-mute}" >&2
      exit 1
      ;;
  esac
''
