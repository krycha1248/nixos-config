{ config, lib, pkgs, ... }:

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

  qsLock = pkgs.writeShellScriptBin "qs-lock" ''
    set -euo pipefail
    if ${pkgs.procps}/bin/pgrep -u "$USER" -f "quickshell-lock" >/dev/null 2>&1; then
      exit 0
    fi
    exec ${pkgs.quickshell}/bin/qs -p "$HOME/.config/quickshell-lock"
  '';

  setWallpaper = pkgs.writeShellScriptBin "set-wallpaper" ''
    set -euo pipefail

    CACHE_DIR="$HOME/.cache/matugen"
    CURRENT_LINK="$CACHE_DIR/current-wallpaper"
    WALLPAPERS_DIR="$HOME/.config/wallpapers"
    DEFAULT_WALL="$WALLPAPERS_DIR/wallpaper3.jpg"

    apply_theme() {
      local WALLPAPER="$1"
      local LIVE="$2"

      mkdir -p "$CACHE_DIR"
      ln -sfn "$WALLPAPER" "$CURRENT_LINK"

      # Pre-blur lockscreen wallpaper for Quickshell lockscreen
      ${pkgs.imagemagick}/bin/magick "$WALLPAPER" \
        -resize 1920x1080^ -gravity center -extent 1920x1080 \
        -blur 0x12 -modulate 82,100,100 -brightness-contrast 0x-6 \
        -quality 90 "$CACHE_DIR/lock-wallpaper.jpg" 2>/dev/null || true

      local FULL_LUMA CLOCK_LUMA TOP_STRIP_MAX MODE TOP_BRIGHT
      FULL_LUMA=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -resize 128x128 -colorspace Gray -format "%[fx:int(mean*100)]" info: 2>/dev/null || echo 20)
      CLOCK_LUMA=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -gravity North -crop 50%x25%+0+10% +repage -resize 128x64 -colorspace Gray -format "%[fx:int(mean*100)]" info: 2>/dev/null || echo 20)
      TOP_STRIP_MAX=$(${pkgs.imagemagick}/bin/magick "$WALLPAPER" -gravity North -crop 100%x6%+0+0 +repage -resize 4x1\! -colorspace Gray -format "%[fx:int(maxima*100)]" info: 2>/dev/null || echo 20)

      if [ "$FULL_LUMA" -ge 55 ]; then
        MODE="light"
      else
        MODE="dark"
      fi

      ${pkgs.matugen}/bin/matugen image "$WALLPAPER" --source-color-index 0 --mode "$MODE"

      if [ "$MODE" = "light" ]; then
        # Light wallpaper: crisp dark text/icons + solid translucent light bar
        cat > "$CACHE_DIR/waybar-contrast.css" <<'EOF'
@define-color bar_bg alpha(@surface_light, 0.65);
@define-color bar_fg @on_surface_light;
@define-color bar_fg_muted @on_surface_variant_light;
@define-color bar_primary @primary_light;
@define-color bar_secondary @secondary_light;
@define-color bar_tertiary @tertiary_light;
@define-color bar_error @error_light;
@define-color bar_shadow rgba(255, 255, 255, 0.45);
EOF
      elif [ "$TOP_STRIP_MAX" -ge 45 ]; then
        # Dark wallpaper with bright/mixed top sky (e.g. sunset): solid translucent dark bar + crisp light text
        cat > "$CACHE_DIR/waybar-contrast.css" <<'EOF'
@define-color bar_bg alpha(@surface_dark, 0.55);
@define-color bar_fg @on_surface_dark;
@define-color bar_fg_muted @on_surface_variant_dark;
@define-color bar_primary @primary_dark;
@define-color bar_secondary @secondary_dark;
@define-color bar_tertiary @tertiary_dark;
@define-color bar_error @error_dark;
@define-color bar_shadow rgba(0, 0, 0, 0.55);
EOF
      else
        # Dark sky at top (e.g. aurora): 100% transparent bar + luminous light text
        cat > "$CACHE_DIR/waybar-contrast.css" <<'EOF'
@define-color bar_bg rgba(0, 0, 0, 0);
@define-color bar_fg @on_surface_dark;
@define-color bar_fg_muted @outline_dark;
@define-color bar_primary @primary_dark;
@define-color bar_secondary @secondary_dark;
@define-color bar_tertiary @tertiary_dark;
@define-color bar_error @error_dark;
@define-color bar_shadow rgba(0, 0, 0, 0.45);
EOF
      fi

      if [ "$MODE" = "light" ] || [ "$CLOCK_LUMA" -ge 45 ]; then
        TOP_BRIGHT=true
      else
        TOP_BRIGHT=false
      fi

      printf '{"top_bright": %s}\n' "$TOP_BRIGHT" > "$CACHE_DIR/quickshell-mode.json"

      # Switch wlogout button icons between black (light mode) and white (dark mode)
      local WLOGOUT_ICON_SUFFIX="white"
      if [ "$MODE" = "light" ]; then
        WLOGOUT_ICON_SUFFIX="black"
      fi
      cat > "$CACHE_DIR/wlogout-icons.css" <<EOF
#lock { background-image: url("file://${./config/wlogout/icons}/lock_''${WLOGOUT_ICON_SUFFIX}.png"); }
#suspend { background-image: url("file://${./config/wlogout/icons}/suspend_''${WLOGOUT_ICON_SUFFIX}.png"); }
#hibernate { background-image: url("file://${./config/wlogout/icons}/hibernate_''${WLOGOUT_ICON_SUFFIX}.png"); }
#logout { background-image: url("file://${./config/wlogout/icons}/logout_''${WLOGOUT_ICON_SUFFIX}.png"); }
#reboot { background-image: url("file://${./config/wlogout/icons}/reboot_''${WLOGOUT_ICON_SUFFIX}.png"); }
#shutdown { background-image: url("file://${./config/wlogout/icons}/shutdown_''${WLOGOUT_ICON_SUFFIX}.png"); }
EOF

      # Update dynamic Papirus-Matugen folder icons
      if [ -f "$CACHE_DIR/folder-colors.env" ]; then
        # shellcheck disable=SC1091
        source "$CACHE_DIR/folder-colors.env"
        local ICON_DIR="$HOME/.local/share/icons/Papirus-Matugen"
        local INHERIT_THEME FOLDER_BODY FOLDER_BACK FOLDER_GLYPH

        if [ "$MODE" = "light" ]; then
          INHERIT_THEME="Papirus-Light"
          FOLDER_BODY="$FOLDER_BODY_LIGHT"
          FOLDER_BACK="$FOLDER_BACK_LIGHT"
          FOLDER_GLYPH="$FOLDER_GLYPH_LIGHT"
        else
          INHERIT_THEME="Papirus-Dark"
          FOLDER_BODY="$FOLDER_BODY_DARK"
          FOLDER_BACK="$FOLDER_BACK_DARK"
          FOLDER_GLYPH="$FOLDER_GLYPH_DARK"
        fi

        rm -rf "$ICON_DIR"
        mkdir -p "$ICON_DIR"
        cp -dR --no-preserve=mode,ownership "${papirusFoldersBase}/." "$ICON_DIR/"
        ${pkgs.findutils}/bin/find "$ICON_DIR" -type f -name '*.svg' -exec \
          ${pkgs.gnused}/bin/sed -i \
            -e "s/#5294e2/$FOLDER_BODY/g" \
            -e "s/#4877b1/$FOLDER_BACK/g" \
            -e "s/#1d344f/$FOLDER_GLYPH/g" {} +

        cat > "$ICON_DIR/index.theme" <<EOF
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
        ${pkgs.gtk3}/bin/gtk-update-icon-cache -q -f -t "$ICON_DIR" 2>/dev/null || true
      fi

      if [ "$LIVE" = "1" ]; then
        if [ "$MODE" = "light" ]; then
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface color-scheme 'prefer-light' 2>/dev/null || true
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3' 2>/dev/null || true
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Light' 2>/dev/null || true
        else
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' 2>/dev/null || true
          ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
        fi
        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Matugen' 2>/dev/null || true

        if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
          ${pkgs.hyprland}/bin/hyprctl hyprpaper wallpaper ",$WALLPAPER,fill" 2>/dev/null | grep -qi "ok" \
            || ${pkgs.hyprland}/bin/hyprctl hyprpaper reload ",$WALLPAPER" >/dev/null 2>&1 \
            || true
          ${pkgs.hyprland}/bin/hyprctl reload >/dev/null 2>&1 || true
        fi

        ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell reloadTheme >/dev/null 2>&1 || true
        ${pkgs.procps}/bin/pkill -SIGUSR2 waybar 2>/dev/null || true
        ${pkgs.mako}/bin/makoctl reload 2>/dev/null || true
      fi
    }

    if [ "''${1:-}" = "--init" ]; then
      mkdir -p "$CACHE_DIR"
      if [ ! -e "$CURRENT_LINK" ]; then
        if [ -e "$DEFAULT_WALL" ]; then
          INIT_WALL="$DEFAULT_WALL"
        else
          INIT_WALL=$(${pkgs.findutils}/bin/find -L "$WALLPAPERS_DIR" -maxdepth 2 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) 2>/dev/null | sort | head -n 1 || true)
        fi
        if [ -n "''${INIT_WALL:-}" ] && [ -e "$INIT_WALL" ]; then
          ln -sfn "$(${pkgs.coreutils}/bin/realpath "$INIT_WALL")" "$CURRENT_LINK"
        fi
      fi
      if [ -e "$CURRENT_LINK" ]; then
        apply_theme "$(${pkgs.coreutils}/bin/realpath "$CURRENT_LINK")" 0 || true
      fi
      exit 0
    fi

    if [ $# -ge 1 ]; then
      WALLPAPER=$(${pkgs.coreutils}/bin/realpath "$1")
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

    mkdir -p "$CACHE_DIR"
    {
      for dir in "$HOME/Pictures/Wallpapers" "$WALLPAPERS_DIR"; do
        [ -d "$dir" ] || continue
        ${pkgs.findutils}/bin/find -L "$dir" -maxdepth 2 -type f \
          \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \)
      done | sort -u
    } | while IFS= read -r img; do
      real=$(${pkgs.coreutils}/bin/realpath "$img")
      name=$(basename "$img")
      is_cur=false
      [ "$real" = "$CURRENT_REAL" ] && is_cur=true
      printf '%s\t%s\t%s\n' "$real" "$name" "$is_cur"
    done | ${pkgs.jq}/bin/jq -R -s '
      split("\n")
      | map(select(length > 0) | split("\t") | {path: .[0], name: .[1], current: (.[2] == "true")})
      | unique_by(.path)
    ' > "$CACHE_DIR/wallpapers.json"

    exec ${pkgs.quickshell}/bin/qs ipc -p "$HOME/.config/quickshell" call shell togglePicker
  '';

  waybarConfigDir = pkgs.runCommand "waybar-config" { } ''
    mkdir -p $out
    sed "s|__WAYBAR_CLOCK_JSON__|${config.home.homeDirectory}/.cache/matugen/waybar-clock.jsonc|g" \
      ${./config/waybar/config.jsonc} > $out/config.jsonc
    {
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/waybar.css");'
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/waybar-contrast.css");'
      cat ${./config/waybar/style.css}
    } > $out/style.css
  '';

  wlogoutConfigDir = pkgs.runCommand "wlogout-config" { } ''
    mkdir -p $out
    cp ${./config/wlogout/layout} $out/layout
    cp -r ${./config/wlogout/icons} $out/icons
    {
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/wlogout.css");'
      echo '@import url("file://${config.home.homeDirectory}/.cache/matugen/wlogout-icons.css");'
      cat ${./config/wlogout/style.css}
    } > $out/style.css
  '';
in
{
  imports = [
    ./programs/desktop.nix
    ./services/desktop.nix
  ];

  home.packages = [
    setWallpaper
    qsLock
  ];

  # ------------------------------------------------------------
  # Stylix
  # ------------------------------------------------------------

  stylix = {
    enable = true;

    base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";

    polarity = "dark";

    # GTK colors are generated dynamically by matugen (~/.cache/matugen/gtk.css)
    targets.gtk.enable = false;

    cursor = {
      package = pkgs.catppuccin-cursors.mochaDark;
      name = "catppuccin-mocha-dark-cursors";
      size = 24;
    };

    fonts = {
      sansSerif = {
        package = pkgs.inter;
        name = "Inter";
      };

      serif = {
        package = pkgs.inter;
        name = "Inter";
      };

      monospace = {
        package = pkgs.jetbrains-mono;
        name = "JetBrains Mono";
      };

      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };

    icons = {
      enable = false;
    };
  };

  gtk = {
    enable = true;

    theme = {
      package = pkgs.adw-gtk3;
      name = "adw-gtk3-dark";
    };

    iconTheme = {
      package = pkgs.papirus-icon-theme;
      name = "Papirus-Matugen";
    };

    font = {
      package = pkgs.inter;
      name = "Inter";
      size = config.stylix.fonts.sizes.applications;
    };

    gtk3 = {
      extraConfig.gtk-application-prefer-dark-theme = true;
      extraCss = ''
        @import url("file://${config.home.homeDirectory}/.cache/matugen/gtk.css");
      '';
    };

    gtk4 = {
      extraConfig.gtk-application-prefer-dark-theme = true;
      extraCss = ''
        @import url("file://${config.home.homeDirectory}/.cache/matugen/gtk.css");
      '';
    };
  };

  home.sessionVariables = {
    QT_WAYLAND_DISABLE_WINDOWDECORATION = 1;
  };

  xdg.configFile."uwsm/env".source =
    "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh";

  # ------------------------------------------------------------
  # XDG config files
  # ------------------------------------------------------------

  xdg.configFile = {
    "hypr/hypridle.conf".source =
      ./config/hypr/hypridle.conf;

    "hypr/hyprland.lua".source =
      ./config/hypr/hyprland.lua;

    "hypr/hyprpaper.conf".source =
      ./config/hypr/hyprpaper.conf;

    "wallpapers".source =
      ./config/wallpapers;

    "matugen".source =
      ./config/matugen;

    "quickshell/shell.qml".source =
      ./config/quickshell/shell.qml;

    "quickshell-lock/shell.qml".source =
      ./config/quickshell-lock/shell.qml;

    "wlogout".source =
      wlogoutConfigDir;

    "waybar".source =
      waybarConfigDir;

    "fuzzel/fuzzel.ini".source =
      ./config/fuzzel/fuzzel.ini;

    "foot/foot.ini".source =
      ./config/foot/foot.ini;

    "mako/config".source =
      ./config/mako/config;

    "Thunar/uca.xml" = {
      source = ./config/Thunar/uca.xml;
      force = true;
    };
  };

  # ------------------------------------------------------------
  # Matugen & Hyprland
  # ------------------------------------------------------------

  home.activation.initMatugen =
    lib.hm.dag.entryBetween [ "reloadHyprland" ] [ "writeBoundary" ] ''
      ${setWallpaper}/bin/set-wallpaper --init || true
    '';

  home.activation.reloadHyprland =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        ${pkgs.hyprland}/bin/hyprctl reload || true
        ${pkgs.procps}/bin/pkill -SIGUSR2 waybar 2>/dev/null || true
        ${pkgs.mako}/bin/makoctl reload 2>/dev/null || true
      fi
    '';

  # ------------------------------------------------------------
  # XDG user directories
  # ------------------------------------------------------------

  xdg.userDirs = {
    enable = true;
    createDirectories = true;

    desktop =
      "${config.home.homeDirectory}/Desktop";

    documents =
      "${config.home.homeDirectory}/Documents";

    download =
      "${config.home.homeDirectory}/Downloads";

    music =
      "${config.home.homeDirectory}/Music";

    pictures =
      "${config.home.homeDirectory}/Pictures";

    publicShare =
      "${config.home.homeDirectory}/Public";

    templates =
      "${config.home.homeDirectory}/Templates";

    videos =
      "${config.home.homeDirectory}/Videos";
  };

  # ------------------------------------------------------------
  # Polkit
  # ------------------------------------------------------------

  services.polkit-gnome = {
    enable = true;
  };

  # ------------------------------------------------------------
  # Home Manager
  # ------------------------------------------------------------

  home.stateVersion = "26.05";
}
