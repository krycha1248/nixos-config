{ lib, pkgs, ... }:

let
  papirusFoldersBase = pkgs.runCommand "papirus-folders-base" { } ''
    for size in 22x22 24x24 32x32 48x48 64x64; do
      src="${pkgs.papirus-icon-theme}/share/icons/Papirus/$size/places"
      dst="$out/$size/places"
      mkdir -p "$dst"
      for f in "$src"/*; do
        base=$(basename "$f")
        case "$base" in
          folder-blue.svg|folder-blue-*.svg|user-blue-*.svg)
            if [ -L "$f" ]; then
              cp -P "$f" "$dst/$base"
            else
              cp "$f" "$dst/$base"
            fi
            ;;
          *)
            if [ -L "$f" ]; then
              target=$(readlink -f "$f")
              case "$(basename "$target")" in
                folder-blue.svg|folder-blue-*.svg|user-blue-*.svg)
                  cp -P "$f" "$dst/$base"
                  ;;
              esac
            fi
            ;;
        esac
      done
    done
  '';

  setWallpaper = pkgs.writeShellScriptBin "set-wallpaper" ''
    set -euo pipefail

    CACHE_DIR="$HOME/.cache/matugen"
    CURRENT_LINK="$CACHE_DIR/current-wallpaper"
    WALLPAPERS_DIR="$HOME/.config/wallpapers"
    DEFAULT_WALL="$WALLPAPERS_DIR/wallpaper4.jpg"

    CLEANUP_PATHS=()
    cleanup() {
      if [ "''${#CLEANUP_PATHS[@]}" -gt 0 ]; then
        ${pkgs.coreutils}/bin/rm -rf "''${CLEANUP_PATHS[@]}" 2>/dev/null || true
      fi
    }
    trap cleanup EXIT

    # Keep stable paths (~/.config/wallpapers/<name>) instead of ephemeral
    # /nix/store/<hash>-hm_wallpapers/<name> paths that turn into dangling symlinks after GC.
    normalize_path() {
      local p="$1"
      case "$p" in
        /nix/store/*)
          local base
          base=$(${pkgs.coreutils}/bin/basename "$p")
          if [ -e "$WALLPAPERS_DIR/$base" ]; then
            printf '%s\n' "$WALLPAPERS_DIR/$base"
            return 0
          fi
          ;;
      esac
      ${pkgs.coreutils}/bin/realpath -s "$p"
    }

    apply_theme() {
      local WALLPAPER="$1"
      local LIVE="$2"

      ${pkgs.coreutils}/bin/mkdir -p "$CACHE_DIR"
      exec 9>"$CACHE_DIR/apply.lock"
      ${pkgs.util-linux}/bin/flock 9
      ${pkgs.coreutils}/bin/ln -sfn "$WALLPAPER" "$CURRENT_LINK"

      # Pre-blur lockscreen wallpaper for Quickshell lockscreen (atomic write)
      local LOCK_TMP="$CACHE_DIR/lock-wallpaper.tmp.$$.jpg"
      CLEANUP_PATHS+=("$LOCK_TMP")
      if ${pkgs.imagemagick}/bin/magick "$WALLPAPER" \
        -resize 1920x1080^ -gravity center -extent 1920x1080 \
        -blur 0x12 -modulate 82,100,100 -brightness-contrast 0x-6 \
        -quality 90 "$LOCK_TMP" 2>/dev/null; then
        ${pkgs.coreutils}/bin/mv -f "$LOCK_TMP" "$CACHE_DIR/lock-wallpaper.jpg"
      else
        ${pkgs.coreutils}/bin/rm -f "$LOCK_TMP"
      fi

      local FULL_LUMA CLOCK_LUMA TOP_STRIP_MAX WALL_LIGHT TOP_BRIGHT
      FULL_LUMA=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -resize 128x128 -colorspace Gray -format "%[fx:int(mean*100)]" info: 2>/dev/null || echo 20)
      CLOCK_LUMA=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -gravity North -crop 50%x25%+0+10% +repage -resize 128x64 -colorspace Gray -format "%[fx:int(mean*100)]" info: 2>/dev/null || echo 20)
      TOP_STRIP_MAX=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -gravity North -crop 100%x6%+0+0 +repage -resize 4x1\! -colorspace Gray -format "%[fx:int(maxima*100)]" info: 2>/dev/null || echo 20)
      [[ "$FULL_LUMA" =~ ^[0-9]+$ ]] || FULL_LUMA=20
      [[ "$CLOCK_LUMA" =~ ^[0-9]+$ ]] || CLOCK_LUMA=20
      [[ "$TOP_STRIP_MAX" =~ ^[0-9]+$ ]] || TOP_STRIP_MAX=20

      if [ "$FULL_LUMA" -ge 55 ]; then
        WALL_LIGHT=true
      else
        WALL_LIGHT=false
      fi

      # Always generate dark mode so apps (GTK/Qt/Kitty/icons) stay dark regardless of wallpaper.
      # quickshell.json still exports explicit *_light/*_dark tokens for Bar and DesktopClock contrast.
      ${pkgs.matugen}/bin/matugen image "$WALLPAPER" --source-color-index 0 --mode dark

      local BAR_MODE
      if [ "$WALL_LIGHT" = "true" ]; then
        BAR_MODE="light"
      elif [ "$TOP_STRIP_MAX" -ge 45 ]; then
        BAR_MODE="dark_scrim"
      else
        BAR_MODE="dark_transparent"
      fi

      if [ "$WALL_LIGHT" = "true" ] || [ "$CLOCK_LUMA" -ge 45 ]; then
        TOP_BRIGHT=true
      else
        TOP_BRIGHT=false
      fi

      local MODE_TMP="$CACHE_DIR/quickshell-mode.json.tmp.$$"
      CLEANUP_PATHS+=("$MODE_TMP")
      printf '{"top_bright": %s, "bar_mode": "%s"}\n' "$TOP_BRIGHT" "$BAR_MODE" > "$MODE_TMP"
      ${pkgs.coreutils}/bin/mv -f "$MODE_TMP" "$CACHE_DIR/quickshell-mode.json"

      # Update dynamic Papirus-Matugen folder icons (always dark variant)
      if [ -f "$CACHE_DIR/folder-colors.env" ]; then
        # shellcheck disable=SC1091
        source "$CACHE_DIR/folder-colors.env"
        local ICON_DIR="$HOME/.local/share/icons/Papirus-Matugen"
        local TMP_ICON_DIR="''${ICON_DIR}.tmp.$$"
        local OLD_ICON_DIR="''${ICON_DIR}.old.$$"
        CLEANUP_PATHS+=("$TMP_ICON_DIR" "$OLD_ICON_DIR")
        local INHERIT_THEME="Papirus-Dark"
        local FOLDER_BODY="$FOLDER_BODY_DARK"
        local FOLDER_BACK="$FOLDER_BACK_DARK"
        local FOLDER_GLYPH="$FOLDER_GLYPH_DARK"

        ${pkgs.coreutils}/bin/rm -rf "$TMP_ICON_DIR"
        ${pkgs.coreutils}/bin/mkdir -p "$TMP_ICON_DIR"
        ${pkgs.coreutils}/bin/cp -dR --no-preserve=mode,ownership "${papirusFoldersBase}/." "$TMP_ICON_DIR/"
        ${pkgs.findutils}/bin/find "$TMP_ICON_DIR" -type f -name '*.svg' -exec \
          ${pkgs.gnused}/bin/sed -i \
            -e "s/#5294e2/$FOLDER_BODY/g" \
            -e "s/#4877b1/$FOLDER_BACK/g" \
            -e "s/#1d344f/$FOLDER_GLYPH/g" {} +

        ${pkgs.coreutils}/bin/cat > "$TMP_ICON_DIR/index.theme" <<EOF
[Icon Theme]
Name=Papirus-Matugen
Comment=Papirus with dynamic Material You folder colors
Inherits=$INHERIT_THEME
Directories=22x22/places,24x24/places,32x32/places,48x48/places,64x64/places

[22x22/places]
Context=Places
Size=22
MinSize=16
MaxSize=24
Type=Scalable

[24x24/places]
Context=Places
Size=24
MinSize=22
MaxSize=32
Type=Scalable

[32x32/places]
Context=Places
Size=32
MinSize=24
MaxSize=48
Type=Scalable

[48x48/places]
Context=Places
Size=48
MinSize=32
MaxSize=64
Type=Scalable

[64x64/places]
Context=Places
Size=64
MinSize=48
MaxSize=256
Type=Scalable
EOF
        ${pkgs.gtk3}/bin/gtk-update-icon-cache -q -f -t "$TMP_ICON_DIR" 2>/dev/null || true

        ${pkgs.coreutils}/bin/mkdir -p "$HOME/.local/share/icons"
        if [ -e "$ICON_DIR" ]; then
          ${pkgs.coreutils}/bin/mv "$ICON_DIR" "$OLD_ICON_DIR"
        fi
        ${pkgs.coreutils}/bin/mv "$TMP_ICON_DIR" "$ICON_DIR"
        ${pkgs.coreutils}/bin/rm -rf "$OLD_ICON_DIR"
      fi

      if [ "$LIVE" = "1" ]; then
        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' 2>/dev/null || true
        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Matugen' 2>/dev/null || true

        if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
          ${pkgs.hyprland}/bin/hyprctl hyprpaper wallpaper ",$WALLPAPER,fill" 2>/dev/null | ${pkgs.gnugrep}/bin/grep -qi "ok" \
            || ${pkgs.hyprland}/bin/hyprctl hyprpaper reload ",$WALLPAPER" >/dev/null 2>&1 \
            || true
          ${pkgs.hyprland}/bin/hyprctl reload >/dev/null 2>&1 || true
        fi

        ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell reloadTheme >/dev/null 2>&1 || true
        ${pkgs.procps}/bin/pkill -USR1 -u "$(${pkgs.coreutils}/bin/id -u)" -x kitty 2>/dev/null || true
      fi
    }

    if [ "''${1:-}" = "--init" ]; then
      ${pkgs.coreutils}/bin/mkdir -p "$CACHE_DIR"
      if [ -L "$CURRENT_LINK" ]; then
        RAW_TARGET=$(${pkgs.coreutils}/bin/readlink "$CURRENT_LINK" 2>/dev/null || true)
        if [ -n "$RAW_TARGET" ]; then
          case "$RAW_TARGET" in
            /*) ;;
            *) RAW_TARGET="$CACHE_DIR/$RAW_TARGET" ;;
          esac
          MIGRATED=$(normalize_path "$RAW_TARGET")
          if [ -e "$MIGRATED" ] && [ "$MIGRATED" != "$RAW_TARGET" ]; then
            ${pkgs.coreutils}/bin/ln -sfn "$MIGRATED" "$CURRENT_LINK"
          fi
        fi
      fi
      if [ ! -e "$CURRENT_LINK" ]; then
        if [ -e "$DEFAULT_WALL" ]; then
          INIT_WALL="$DEFAULT_WALL"
        else
          INIT_WALL=$(${pkgs.findutils}/bin/find -L "$WALLPAPERS_DIR" -maxdepth 2 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) 2>/dev/null | ${pkgs.coreutils}/bin/sort | ${pkgs.coreutils}/bin/head -n 1 || true)
        fi
        if [ -n "''${INIT_WALL:-}" ] && [ -e "$INIT_WALL" ]; then
          ${pkgs.coreutils}/bin/ln -sfn "$(normalize_path "$INIT_WALL")" "$CURRENT_LINK"
        fi
      fi
      if [ -e "$CURRENT_LINK" ]; then
        CUR_TARGET=$(${pkgs.coreutils}/bin/readlink "$CURRENT_LINK" 2>/dev/null || printf '%s' "$CURRENT_LINK")
        case "$CUR_TARGET" in
          /*) ;;
          *) CUR_TARGET="$CACHE_DIR/$CUR_TARGET" ;;
        esac
        apply_theme "$(normalize_path "$CUR_TARGET")" 0 || true
      fi
      exit 0
    fi

    if [ $# -ge 1 ]; then
      WALLPAPER=$(normalize_path "$1")
      if [ ! -f "$WALLPAPER" ]; then
        echo "Wallpaper not found: $WALLPAPER" >&2
        exit 1
      fi
      apply_theme "$WALLPAPER" 1
      exit 0
    fi

    # No arguments: toggle visual wallpaper picker via Quickshell IPC
    CURRENT_REAL=""
    if [ -e "$CURRENT_LINK" ]; then
      CURRENT_REAL=$(${pkgs.coreutils}/bin/realpath "$CURRENT_LINK" 2>/dev/null || true)
    fi

    ${pkgs.coreutils}/bin/mkdir -p "$CACHE_DIR"
    WALLS_TMP="$CACHE_DIR/wallpapers.json.tmp.$$"
    CLEANUP_PATHS+=("$WALLS_TMP")
    {
      for dir in "$HOME/Pictures/Wallpapers" "$WALLPAPERS_DIR"; do
        [ -d "$dir" ] || continue
        ${pkgs.findutils}/bin/find -L "$dir" -maxdepth 2 -type f \
          \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) 2>/dev/null || true
      done | ${pkgs.coreutils}/bin/sort -u
    } | while IFS= read -r img; do
      stable=$(normalize_path "$img")
      real=$(${pkgs.coreutils}/bin/realpath "$img")
      name=$(${pkgs.coreutils}/bin/basename "$img")
      is_cur=false
      [ "$real" = "$CURRENT_REAL" ] && is_cur=true
      printf '%s\t%s\t%s\n' "$stable" "$name" "$is_cur"
    done | ${pkgs.jq}/bin/jq -R -s '
      split("\n")
      | map(select(length > 0) | split("\t") | {path: .[0], name: .[1], current: (.[2] == "true")})
      | unique_by(.path)
    ' > "$WALLS_TMP"
    ${pkgs.coreutils}/bin/mv -f "$WALLS_TMP" "$CACHE_DIR/wallpapers.json"

    exec ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell togglePicker
  '';
in
{
  home.packages = [
    setWallpaper
  ];

  xdg.configFile = {
    "wallpapers".source = ../config/wallpapers;
    "matugen".source = ../config/matugen;
  };

  home.activation.initMatugen =
    lib.hm.dag.entryBetween [ "reloadHyprland" ] [ "writeBoundary" ] ''
      if [ ! -v DRY_RUN ]; then
        ${setWallpaper}/bin/set-wallpaper --init || true
      fi
    '';
}
