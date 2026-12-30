{ config, pkgs, ... }:

let
  flakeDir = "${config.home.homeDirectory}/nixos";
  cacheDir = "${config.xdg.cacheHome}/nixos-update-notifier";

  checkUpdates = pkgs.writeShellScriptBin "nixos-check-updates" ''
    set -euo pipefail

    FORCE=0
    if [ "''${1:-}" = "--force" ] || [ "''${1:-}" = "-f" ]; then
      FORCE=1
    fi

    FLAKE_DIR="${flakeDir}"
    CACHE_DIR="${cacheDir}"
    STATE_FILE="$CACHE_DIR/last-notified"
    LOCK_FILE="$CACHE_DIR/check.lock"

    [ -d "$FLAKE_DIR/.git" ] || exit 0
    ${pkgs.coreutils}/bin/mkdir -p "$CACHE_DIR"

    exec 9>"$LOCK_FILE"
    ${pkgs.util-linux}/bin/flock -n 9 || exit 0

    export GIT_TERMINAL_PROMPT=0

    GIT="${pkgs.git}/bin/git"
    JQ="${pkgs.jq}/bin/jq"
    NIX="${pkgs.nix}/bin/nix"
    NOTIFY="${pkgs.libnotify}/bin/notify-send"

    notify_once() {
      local key="$1"
      local title="$2"
      local body="$3"

      if [ "$FORCE" -eq 0 ] && [ -f "$STATE_FILE" ] && [ "$(${pkgs.coreutils}/bin/cat "$STATE_FILE")" = "$key" ]; then
        return 0
      fi

      "$NOTIFY" \
        -a "NixOS Updates" \
        -i software-update-available-symbolic \
        -u normal \
        -- "$title" "$body"

      printf '%s\n' "$key" > "$STATE_FILE"
    }

    # 1. Check if the tracked remote branch (e.g. origin/master or origin/main)
    #    already has commits from another host.
    if "$GIT" -C "$FLAKE_DIR" remote get-url origin >/dev/null 2>&1; then
      REMOTE_REF=$("$GIT" -C "$FLAKE_DIR" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || true)
      if [ -z "$REMOTE_REF" ]; then
        REMOTE_REF=$("$GIT" -C "$FLAKE_DIR" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)
      fi
      REMOTE_BRANCH=""
      case "$REMOTE_REF" in
        origin/*) REMOTE_BRANCH="''${REMOTE_REF#origin/}" ;;
      esac
      if [ -n "$REMOTE_BRANCH" ] && "$GIT" -C "$FLAKE_DIR" fetch --quiet origin "$REMOTE_BRANCH" 2>/dev/null; then
        AHEAD=$("$GIT" -C "$FLAKE_DIR" rev-list --count "HEAD..origin/$REMOTE_BRANCH" 2>/dev/null || echo 0)
        if [ "$AHEAD" -gt 0 ]; then
          REMOTE_REV=$("$GIT" -C "$FLAKE_DIR" rev-parse --short "origin/$REMOTE_BRANCH")
          SUBJECT=$("$GIT" -C "$FLAKE_DIR" log -1 --pretty=%s "origin/$REMOTE_BRANCH")
          notify_once \
            "remote:$REMOTE_REV" \
            "NixOS updates on origin/$REMOTE_BRANCH" \
            "$AHEAD commit(s) ahead ($REMOTE_REV): $SUBJECT"
          exit 0
        fi
      fi
    fi

    # 2. Check for flake.lock updates in a temporary detached worktree.
    TMP_DIR=$(${pkgs.coreutils}/bin/mktemp -d)
    WORKTREE="$TMP_DIR/worktree"
    cleanup() {
      "$GIT" -C "$FLAKE_DIR" worktree remove --force "$WORKTREE" >/dev/null 2>&1 || true
      "$GIT" -C "$FLAKE_DIR" worktree prune >/dev/null 2>&1 || true
      ${pkgs.coreutils}/bin/rm -rf "$TMP_DIR"
    }
    trap cleanup EXIT

    "$GIT" -C "$FLAKE_DIR" worktree prune >/dev/null 2>&1 || true
    "$GIT" -C "$FLAKE_DIR" worktree add --detach --quiet "$WORKTREE" HEAD
    ${pkgs.coreutils}/bin/cp "$WORKTREE/flake.lock" "$TMP_DIR/old.lock"

    # Fail silently when offline or rate-limited (details still go to journald).
    if ! "$NIX" --extra-experimental-features "nix-command flakes" flake update --flake "$WORKTREE" 2>&1; then
      exit 0
    fi

    if ${pkgs.diffutils}/bin/cmp -s "$TMP_DIR/old.lock" "$WORKTREE/flake.lock"; then
      ${pkgs.coreutils}/bin/rm -f "$STATE_FILE"
      if [ "$FORCE" -eq 1 ]; then
        "$NOTIFY" \
          -a "NixOS Updates" \
          -i object-select-symbolic \
          -u low \
          "NixOS is up to date" \
          "No flake input updates available."
      fi
      exit 0
    fi

    NEW_HASH=$(${pkgs.coreutils}/bin/sha256sum "$WORKTREE/flake.lock" | ${pkgs.gawk}/bin/awk '{print $1}')

    CHANGED_INPUTS=$(
      "$JQ" -rn --slurpfile old "$TMP_DIR/old.lock" --slurpfile new "$WORKTREE/flake.lock" '
        def input_hash($doc; $name):
          ($doc.nodes.root.inputs[$name] | if type == "array" then .[-1] else . end) as $node |
          if $node == null then "" else ($doc.nodes[$node].locked.narHash // $doc.nodes[$node].locked.rev // "") end;

        [
          ($new[0].nodes.root.inputs | keys[]) as $k |
          select(input_hash($old[0]; $k) != input_hash($new[0]; $k)) |
          $k
        ] | join(", ")
      '
    )

    if [ -n "$CHANGED_INPUTS" ]; then
      BODY="Inputs: $CHANGED_INPUTS"
    else
      BODY="Transitive flake inputs have updates available."
    fi

    notify_once \
      "lock:$NEW_HASH" \
      "NixOS updates available" \
      "$BODY"
  '';
in
{
  home.packages = [
    checkUpdates
  ];

  systemd.user.services.nixos-update-notifier = {
    Unit = {
      Description = "Check NixOS flake for available updates";
      PartOf = [ "graphical-session.target" ];
      After = [
        "graphical-session.target"
        "quickshell.service"
      ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "${checkUpdates}/bin/nixos-check-updates";
      Nice = 10;
      IOSchedulingClass = "idle";
      CPUSchedulingPolicy = "batch";
    };
  };

  systemd.user.timers.nixos-update-notifier = {
    Unit = {
      Description = "Periodically check NixOS flake for updates";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Timer = {
      OnActiveSec = "10m";
      OnUnitActiveSec = "6h";
      RandomizedDelaySec = "10m";
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
