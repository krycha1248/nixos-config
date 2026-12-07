{ config, lib, pkgs, ... }:

let
  mprisNotify = pkgs.writeShellScript "mpris-notify" ''
    set -u

    ART_FILE="''${XDG_RUNTIME_DIR:-/tmp}/mpris-art.img"
    LAST_KEY=""
    LAST_ART_URL=""
    SEP=$'\x1f'

    ${pkgs.playerctl}/bin/playerctl --follow metadata \
      --format "{{status}}''${SEP}{{playerName}}''${SEP}{{title}}''${SEP}{{artist}}''${SEP}{{mpris:artUrl}}" \
      2>/dev/null | while IFS="$SEP" read -r STATUS PLAYER TITLE ARTIST ART_URL; do
      [ "$STATUS" = "Playing" ] || continue
      [ -n "$TITLE" ] || continue

      KEY="$PLAYER|$TITLE|$ARTIST"
      [ "$KEY" = "$LAST_KEY" ] && continue
      LAST_KEY="$KEY"

      ICON="audio-x-generic"
      if [ -n "$ART_URL" ]; then
        case "$ART_URL" in
          file://*)
            LOCAL_PATH="''${ART_URL#file://}"
            LOCAL_PATH="''${LOCAL_PATH//%20/ }"
            [ -r "$LOCAL_PATH" ] && ICON="$LOCAL_PATH"
            ;;
          http://*|https://*)
            if [ "$ART_URL" != "$LAST_ART_URL" ] || [ ! -s "$ART_FILE" ]; then
              if ${pkgs.curl}/bin/curl -fsSL --max-time 3 -o "$ART_FILE.tmp" "$ART_URL" 2>/dev/null; then
                mv -f "$ART_FILE.tmp" "$ART_FILE"
                LAST_ART_URL="$ART_URL"
              else
                rm -f "$ART_FILE.tmp"
              fi
            fi
            [ -s "$ART_FILE" ] && ICON="$ART_FILE"
            ;;
        esac
      fi

      BODY="$ARTIST"
      [ -z "$BODY" ] && BODY="$PLAYER"

      ${pkgs.libnotify}/bin/notify-send \
        -u low \
        -i "$ICON" \
        -h string:x-canonical-private-synchronous:mpris-track \
        "$TITLE" "$BODY" 2>/dev/null || true
    done
  '';
in
{
  systemd.user.services.mako = {
    Unit = {
      Description = "Lightweight Wayland notification daemon";
      Documentation = [ "man:mako(1)" ];
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      X-Restart-Triggers = [
        "${config.xdg.configFile."mako/config".source}"
      ];
    };

    Service = {
      Type = "dbus";
      BusName = "org.freedesktop.Notifications";
      Environment = [
        "GDK_PIXBUF_MODULE_FILE=${pkgs.librsvg}/${pkgs.gdk-pixbuf.moduleDir}.cache"
      ];
      ExecCondition = "${pkgs.runtimeShell} -c '[ -n \"$WAYLAND_DISPLAY\" ]'";
      ExecStart = "${pkgs.mako}/bin/mako";
      ExecReload = "${pkgs.mako}/bin/makoctl reload";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.waybar = {
    Unit = {
      Description = "Waybar";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.waybar}/bin/waybar";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.hypridle = {
    Unit = {
      Description = "Hypridle";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.hypridle}/bin/hypridle";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.sway-audio-idle-inhibit = {
    Unit = {
      Description = "Inhibit idle/sleep while audio is active";
      PartOf = [ "graphical-session.target" ];
      After = [
        "graphical-session.target"
        "pipewire-pulse.service"
      ];
    };

    Service = {
      ExecStart = "${pkgs.sway-audio-idle-inhibit}/bin/sway-audio-idle-inhibit";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.hyprpaper = {
    Unit = {
      Description = "Hyprpaper";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.hyprpaper}/bin/hyprpaper";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.poweralertd = {
    Unit = {
      Description = "Power Alert Daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.poweralertd}/bin/poweralertd";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.quickshell = {
    Unit = {
      Description = "QuickShell";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.quickshell}/bin/quickshell -p ${config.home.homeDirectory}/.config/quickshell";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.hyprmoncfgd = {
    Unit = {
      Description = "Hyprmoncfg automatic monitor profile switcher daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.hyprmoncfg}/bin/hyprmoncfgd";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.mpris-notify = {
    Unit = {
      Description = "MPRIS track change notifications";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${mprisNotify}";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
