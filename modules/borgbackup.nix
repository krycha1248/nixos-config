{
  host,
  config,
  pkgs,
  lib,
  ...
}:

let
  borgHost = "backup.wlodek.lan";
  borgPort = "220";
  borgUser = "borg";
  borgKeyDir = "/etc/borg-backup";

  notifyAll = pkgs.writeShellScript "borg-notify-all" ''
    urgency="$1"
    timeout="$2"
    title="$3"
    body="$4"
    for ud in /run/user/[0-9]*; do
      [ -S "$ud/bus" ] || continue
      uid=$(${pkgs.coreutils}/bin/basename "$ud")
      user=$(${pkgs.coreutils}/bin/id -nu "$uid")
      [ "$user" = "krystian" ] || continue
      ${pkgs.util-linux}/bin/runuser -u "$user" -- ${pkgs.coreutils}/bin/env \
        DBUS_SESSION_BUS_ADDRESS="unix:path=$ud/bus" \
        ${pkgs.libnotify}/bin/notify-send \
        -u "$urgency" -a BorgBackup -t "$timeout" -- "$title" "$body"
    done
    exit 0
  '';
in

{
  services.borgbackup.jobs.home = {
    paths = [ "/home/krystian" ];

    # Home-wide backup minus everything regenerable
    exclude = [
      # System caches & trash
      "re:(^|/)\\.cache(/|$)"
      "re:(^|/)\\.nv(/|$)"
      "re:(^|/)\\.local/share/Trash(/|$)"

      # NOTE: borg matches patterns against paths WITHOUT the leading slash,
      # so anchors must be "^home/..." not "^/home/..."
      "re:(^|/)\\.steam(/|$)"
      "re:^home/krystian/\\.local/share/Steam(/|$)"

      # VMs, emulators and container storage
      "re:^home/krystian/VirtualBox VMs(/|$)"
      "re:^home/krystian/Android(/|$)"
      "re:(^|/)\\.android/(avd|cache|build-cache)(/|$)"
      "re:(^|/)\\.local/share/docker(/|$)"
      "re:(^|/)\\.local/share/bottles(/|$)"
      "re:(^|/)\\.local/share/umu(/|$)"

      # Dev artifacts
      "re:(^|/)node_modules(/|$)"
      "re:(^|/)\\.gradle(/|$)"
      "re:(^|/)\\.npm(/|$)"
      "re:(^|/)\\.dotnet(/|$)"
      "re:(^|/)\\.local/share/pnpm/store(/|$)"
      "re:^home/krystian/\\.arduino15/(packages|staging)(/|$)"

      # Electron / Chromium app caches (Chrome, VSCode, Cursor, Discord, Teams...)
      "re:(^|/)(Cache|Code Cache|GPUCache|GPUCacheData|GPUPersistentCache|ShaderCache|GrShaderCache|DawnGraphiteCache|DawnWebGPUCache|Shared Dictionary)(/|$)"
      "re:(^|/)Service Worker/(CacheStorage|ScriptCache)(/|$)"
      "re:(^|/)\\.config/Code/(CachedExtensionVSIXs|CachedData)(/|$)"
      "re:(^|/)\\.config/Cursor/(CachedExtensionVSIXs|CachedData)(/|$)"
      "re:(^|/)google-chrome/Default/Extensions(/|$)"
      "re:(^|/)google-chrome/extensions_crx_cache(/|$)"
      "re:(^|/)google-chrome/component_crx_cache(/|$)"
      "re:(^|/)google-chrome/optimization_guide_model_store(/|$)"

      # Misc regenerable files
      "re:(^|/)\\.zcompdump[^/]*$"
      "re:^home/krystian/\\.local/share/icons/Papirus-Matugen(/|$)"
    ];

    repo = "ssh://${borgUser}@${borgHost}:${borgPort}/srv/borg/${host}";

    encryption = {
      mode = "repokey-blake2";
      passCommand = "cat ${borgKeyDir}/passphrase";
    };

    environment = {
      BORG_RSH =
        "${pkgs.openssh}/bin/ssh -i ${borgKeyDir}/id_ed25519 -o UserKnownHostsFile=${borgKeyDir}/known_hosts -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=30 -o ServerAliveInterval=30 -o ServerAliveCountMax=3";
    };

    compression = "auto,zstd";

    startAt = "daily";
    persistentTimer = true;

    doInit = true;

    prune.keep = {
      within = "1d";
      daily = 7;
      weekly = 4;
      monthly = 6;
    };
  };

  systemd.services =
    {
      "borg-notify-failure@" = {
        description = "Notify about failed backup (%i)";
        serviceConfig = {
          Type = "oneshot";
          ExecStart =
            let
              notifyScript = pkgs.writeShellScript "borg-notify-failure" ''
                marker="/run/borg-notify/$1.unreachable"
                if [ -f "$marker" ]; then
                  ${pkgs.coreutils}/bin/rm -f "$marker"
                  ${notifyAll} normal 10000 \
                    "Backup skipped" \
                    "${borgHost} unreachable — will retry on next scheduled run"
                else
                  ${notifyAll} critical 0 \
                    "Backup failed" \
                    "Unit: $1 — see journalctl -u $1"
                fi
              '';
            in
            "${notifyScript} %i";
        };
      };

      "borg-notify-success@" = {
        description = "Notify about successful backup (%i)";
        serviceConfig = {
          Type = "oneshot";
          ExecStart =
            let
              notifyScript = pkgs.writeShellScript "borg-notify-success" ''
                ${notifyAll} normal 10000 \
                  "Backup completed" \
                  "$1 finished successfully"
              '';
            in
            "${notifyScript} %i";
        };
      };
    }
    // builtins.listToAttrs (
      builtins.map
        (name: {
          name = "borgbackup-job-${name}";
          value = {
            onFailure = [ "borg-notify-failure@%N.service" ];
            onSuccess = [ "borg-notify-success@%N.service" ];

            serviceConfig = {
              TimeoutStartSec = "2h";
              RuntimeDirectory = "borg-notify";
              RuntimeDirectoryPreserve = "yes";
            };

            preStart = lib.mkBefore ''
              marker="/run/borg-notify/borgbackup-job-${name}.unreachable"
              ${pkgs.coreutils}/bin/rm -f "$marker"
              echo "Waiting for network (${borgHost})..."
              tries=60
              until ${pkgs.iputils}/bin/ping -c1 -W2 ${borgHost} >/dev/null 2>&1; do
                tries=$((tries - 1))
                if [ "$tries" -le 0 ]; then
                  echo "Network unreachable: ${borgHost}" >&2
                  ${pkgs.coreutils}/bin/touch "$marker"
                  exit 1
                fi
                ${pkgs.coreutils}/bin/sleep 5
              done
            '';
          };
        })
        (builtins.attrNames config.services.borgbackup.jobs)
    );

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "borgctl" ''
      export BORG_REPO="''${BORG_REPO:-ssh://${borgUser}@${borgHost}:${borgPort}/srv/borg/${host}}"
      export BORG_RSH="${pkgs.openssh}/bin/ssh -i ${borgKeyDir}/id_ed25519 -o UserKnownHostsFile=${borgKeyDir}/known_hosts -o IdentitiesOnly=yes"
      export BORG_PASSCOMMAND="${pkgs.coreutils}/bin/cat ${borgKeyDir}/passphrase"
      exec ${pkgs.borgbackup}/bin/borg "$@"
    '')
  ];
}
