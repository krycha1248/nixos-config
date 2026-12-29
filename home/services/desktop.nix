{ config, pkgs, ... }:

let
  # Skip storing sensitive clipboard entries (e.g. passwords copied from Bitwarden)
  # advertised with the standard Wayland/KDE password manager hint MIME type.
  cliphistStoreSafe = pkgs.writeShellScript "cliphist-store-safe" ''
    if ${pkgs.wl-clipboard}/bin/wl-paste --list-types 2>/dev/null | ${pkgs.gnugrep}/bin/grep -qx 'x-kde-passwordManagerHint'; then
      exit 0
    fi
    exec ${pkgs.cliphist}/bin/cliphist store
  '';
in
{
  systemd.user.services.hypridle = {
    Unit = {
      Description = "Hypridle";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      X-Restart-Triggers = [
        "${config.xdg.configFile."hypr/hypridle.conf".source}"
      ];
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
      X-Restart-Triggers = [
        "${config.xdg.configFile."hypr/hyprpaper.conf".source}"
      ];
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
      After = [
        "graphical-session.target"
        "quickshell.service"
      ];
    };

    Service = {
      ExecStart = "${pkgs.poweralertd}/bin/poweralertd -s";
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
      X-Restart-Triggers = [
        "${config.xdg.configFile."quickshell".source}"
      ];
    };

    Service = {
      Environment = [ "QT_QPA_PLATFORMTHEME=gtk3" ];
      ExecStart = "${pkgs.quickshell}/bin/quickshell -p ${config.home.homeDirectory}/.config/quickshell";
      KillMode = "process";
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
      ExecStart = "${pkgs.hyprmoncfg}/bin/hyprmoncfgd --wake-settle 5s";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.hyprsunset = {
    Unit = {
      Description = "Hyprsunset blue-light filter daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      X-Restart-Triggers = [
        "${config.xdg.configFile."hypr/hyprsunset.conf".source}"
      ];
    };

    Service = {
      ExecStart = "${pkgs.hyprsunset}/bin/hyprsunset";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.wl-clip-persist = {
    Unit = {
      Description = "Persist Wayland clipboard after source application exits";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      # Skip persisting sensitive clipboard entries (e.g. passwords copied from Bitwarden)
      # advertised with the standard Wayland/KDE password manager hint MIME type.
      ExecStart = "${pkgs.wl-clip-persist}/bin/wl-clip-persist --clipboard regular --all-mime-type-regex '^(?!x-kde-passwordManagerHint$).*'";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.cliphist-text = {
    Unit = {
      Description = "Clipboard history watcher (text)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${cliphistStoreSafe}";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.cliphist-image = {
    Unit = {
      Description = "Clipboard history watcher (images)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type image --watch ${pkgs.cliphist}/bin/cliphist store";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services.udiskie = {
    Unit = {
      Description = "Automount removable drives";
      PartOf = [ "graphical-session.target" ];
      After = [
        "graphical-session.target"
        "quickshell.service"
      ];
    };

    Service = {
      ExecStart = "${pkgs.udiskie}/bin/udiskie --notify";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
