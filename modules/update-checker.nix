# Home Manager module that checks the local NixOS config git repo for upstream
# updates on login/restart and on system wakeup from suspend/hibernate.
# When newer commits are available on the remote default branch, it displays a
# KDE Plasma notification with a "Pull & Rebuild" action that opens Konsole to
# fast-forward pull and run `nh os switch`.

{ pkgs, flakeHost ? "default", ... }:

let
  rebuildScript = pkgs.writeShellApplication {
    name = "nixos-pull-and-rebuild";
    runtimeInputs = with pkgs; [ coreutils git gnused openssh nh ];
    text = ''
      set +o errexit
      set -uo pipefail

      # Ensure NixOS setuid wrappers (sudo) and system binaries take precedence.
      export PATH="/run/wrappers/bin:/run/current-system/sw/bin:$HOME/.nix-profile/bin:$PATH"

      REPO_DIR="''${1:-}"
      BRANCH="''${2:-}"
      HOST="''${3:-${flakeHost}}"

      if [ -z "$REPO_DIR" ]; then
        for candidate in "$HOME/NixOS" "$HOME/nixos-config/NixOS" "''${NH_OS_FLAKE:-}" "''${NH_FLAKE:-}"; do
          if [ -n "$candidate" ] && [ -d "$candidate/.git" ]; then
            REPO_DIR="$candidate"
            break
          fi
        done
      fi

      if [ -z "$REPO_DIR" ] || [ ! -d "$REPO_DIR/.git" ]; then
        echo "Error: Could not find NixOS git repository."
        read -rp "Press Enter to close..."
        exit 1
      fi

      cd "$REPO_DIR" || exit 1

      if [ -z "$BRANCH" ]; then
        BRANCH="$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||' || true)"
        if [ -z "$BRANCH" ]; then
          if git show-ref --verify --quiet refs/remotes/origin/main || git show-ref --verify --quiet refs/heads/main; then
            BRANCH="main"
          else
            BRANCH="master"
          fi
        fi
      fi

      printf '\033]0;NixOS Config Update (%s)\007' "$HOST"
      echo "=== NixOS Config Update ==="
      echo "Repo:   $REPO_DIR"
      echo "Branch: $BRANCH"
      echo "Host:   $HOST"
      echo

      CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
      if [ "$CURRENT_BRANCH" != "$BRANCH" ]; then
        echo "Warning: Repository is currently on branch '$CURRENT_BRANCH' instead of '$BRANCH'."
        read -rp "Switch to '$BRANCH' and continue? [y/N] " REPLY
        if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
          echo "Aborted."
          read -rp "Press Enter to close..."
          exit 0
        fi
        if ! git checkout "$BRANCH"; then
          echo
          echo "Failed to switch to '$BRANCH'."
          read -rp "Press Enter to close..."
          exit 1
        fi
      fi

      if [ -n "$(git status --porcelain)" ]; then
        echo "Warning: Working tree has uncommitted changes:"
        git status --short
        echo
        read -rp "Continue pulling anyway? [y/N] " REPLY
        if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
          echo "Aborted. Commit or stash your changes first."
          read -rp "Press Enter to close..."
          exit 0
        fi
      fi

      echo "Fetching origin/$BRANCH..."
      if ! git fetch origin "$BRANCH"; then
        echo
        echo "Error: git fetch failed."
        read -rp "Press Enter to close..."
        exit 1
      fi

      echo
      echo "Incoming commits:"
      git log --oneline --decorate "HEAD..origin/$BRANCH" || true
      echo

      echo "Pulling origin/$BRANCH (fast-forward only)..."
      if ! git pull --ff-only origin "$BRANCH"; then
        echo
        echo "Error: Fast-forward pull failed (local branch may have diverged)."
        read -rp "Press Enter to close..."
        exit 1
      fi

      echo
      echo "Rebuilding NixOS configuration for '$HOST'..."
      if nh os switch --hostname "$HOST" "$REPO_DIR"; then
        echo
        echo "=== NixOS rebuild completed successfully! ==="
      else
        STATUS=$?
        echo
        echo "=== NixOS rebuild failed (exit code $STATUS) ==="
      fi

      echo
      read -rp "Press Enter to close..."
    '';
  };

  checkScript = pkgs.writeShellApplication {
    name = "nixos-check-updates";
    runtimeInputs = with pkgs; [
      coreutils
      git
      gnugrep
      gnused
      kdePackages.konsole
      libnotify
      networkmanager
      openssh
      systemd
    ];
    text = ''
      set -euo pipefail

      FORCE=0
      if [ "''${1:-}" = "--force" ]; then
        FORCE=1
      fi

      # Locate the local NixOS config repo across machines.
      REPO_DIR=""
      for candidate in "$HOME/NixOS" "$HOME/nixos-config/NixOS" "''${NH_OS_FLAKE:-}" "''${NH_FLAKE:-}"; do
        if [ -n "$candidate" ] && [ -d "$candidate/.git" ]; then
          REPO_DIR="$candidate"
          break
        fi
      done

      if [ -z "$REPO_DIR" ]; then
        echo "NixOS config git repository not found; skipping update check."
        exit 0
      fi

      # Wait up to 30s for NetworkManager to report connectivity (returns immediately if online).
      if ! nm-online -q -t 30; then
        echo "Network offline after waiting 30s; skipping update check."
        exit 0
      fi

      # Detect default branch (prefers origin/HEAD, falls back to main then master).
      BRANCH="$(git -C "$REPO_DIR" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||' || true)"
      if [ -z "$BRANCH" ]; then
        if git -C "$REPO_DIR" show-ref --verify --quiet refs/remotes/origin/main || git -C "$REPO_DIR" show-ref --verify --quiet refs/heads/main; then
          BRANCH="main"
        else
          BRANCH="master"
        fi
      fi

      LOCAL_REV="$(git -C "$REPO_DIR" rev-parse HEAD)"
      REMOTE_REV=""
      FETCHED=0

      # Try non-interactive git fetch first (never blocks on SSH passphrases).
      if GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" \
        git -C "$REPO_DIR" fetch --quiet origin "$BRANCH" 2>/dev/null; then
        REMOTE_REV="$(git -C "$REPO_DIR" rev-parse "origin/$BRANCH")"
        FETCHED=1
      else
        # Fallback for public GitHub repos when SSH agent isn't unlocked yet on boot.
        ORIGIN_URL="$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null || true)"
        HTTPS_URL=""
        case "$ORIGIN_URL" in
          git@github.com:*)
            HTTPS_URL="https://github.com/''${ORIGIN_URL#git@github.com:}"
            ;;
          https://*)
            HTTPS_URL="$ORIGIN_URL"
            ;;
        esac

        if [ -n "$HTTPS_URL" ]; then
          REMOTE_REV="$(GIT_TERMINAL_PROMPT=0 git ls-remote "$HTTPS_URL" "refs/heads/$BRANCH" 2>/dev/null | cut -f1 || true)"
        fi
      fi

      if [ -z "$REMOTE_REV" ]; then
        echo "Could not reach remote for $REPO_DIR ($BRANCH); skipping."
        exit 0
      fi

      # Nothing to do if already on remote commit, or if remote is already an ancestor of HEAD.
      if [ "$LOCAL_REV" = "$REMOTE_REV" ]; then
        echo "NixOS config is up to date ($BRANCH @ ''${LOCAL_REV:0:7})."
        exit 0
      fi
      if [ "$FETCHED" -eq 1 ] && git -C "$REPO_DIR" merge-base --is-ancestor "$REMOTE_REV" HEAD 2>/dev/null; then
        echo "Local HEAD already contains origin/$BRANCH; skipping."
        exit 0
      fi

      # Wait until the desktop session is unlocked so the notification isn't lost
      # behind the lock screen right after resuming from suspend.
      if [ "$FORCE" -eq 0 ]; then
        WAS_LOCKED=0
        LOCK_WAITED=0
        while busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive 2>/dev/null | grep -q 'true'; do
          WAS_LOCKED=1
          if [ "$LOCK_WAITED" -ge 3600 ]; then
            echo "Screen remained locked for 1 hour; skipping notification for now."
            exit 0
          fi
          sleep 2
          LOCK_WAITED=$((LOCK_WAITED + 2))
        done
        if [ "$WAS_LOCKED" -eq 1 ]; then
          # Give kscreenlocker and Plasma a moment to finish restoring the desktop.
          sleep 2
        fi
      fi

      # Ensure the KDE Plasma notification daemon is ready on the session bus.
      BUS_WAITED=0
      while ! busctl --user status org.freedesktop.Notifications >/dev/null 2>&1; do
        if [ "$BUS_WAITED" -ge 15 ]; then
          echo "org.freedesktop.Notifications not available on session D-Bus; skipping."
          exit 0
        fi
        sleep 1
        BUS_WAITED=$((BUS_WAITED + 1))
      done

      # Cooldown: avoid spamming notifications for the same commit within 10 minutes
      # (e.g., quick lid close/reopen).
      STATE_DIR="$HOME/.local/state/nixos-update-checker"
      STATE_FILE="$STATE_DIR/last-notified"
      ID_FILE="$STATE_DIR/last-id"
      mkdir -p "$STATE_DIR"
      NOW="$(date +%s)"
      COOLDOWN_SEC=600

      if [ "$FORCE" -eq 0 ] && [ -f "$STATE_FILE" ]; then
        read -r LAST_REV LAST_TIME < "$STATE_FILE" || true
        if [ "''${LAST_REV:-}" = "$REMOTE_REV" ] && [ $((NOW - ''${LAST_TIME:-0})) -lt "$COOLDOWN_SEC" ]; then
          echo "Already notified for ''${REMOTE_REV:0:7} recently; skipping."
          exit 0
        fi
      fi

      printf '%s %s\n' "$REMOTE_REV" "$NOW" > "$STATE_FILE"

      if [ "$FETCHED" -eq 1 ]; then
        BEHIND_COUNT="$(git -C "$REPO_DIR" rev-list --count "HEAD..origin/$BRANCH")"
        LATEST_MSG="$(git -C "$REPO_DIR" log -1 --pretty=%s "origin/$BRANCH")"
        if [ "$BEHIND_COUNT" -eq 1 ]; then
          BODY="1 new commit on $BRANCH: $LATEST_MSG"
        else
          BODY="$BEHIND_COUNT new commits on $BRANCH. Latest: $LATEST_MSG"
        fi
      else
        BODY="Newer commits are available on origin/$BRANCH (''${REMOTE_REV:0:7})."
      fi

      # Replace any previous update notification instead of stacking duplicates.
      REPLACE_ARGS=()
      if [ -f "$ID_FILE" ]; then
        OLD_ID="$(cat "$ID_FILE" 2>/dev/null || true)"
        if [[ "$OLD_ID" =~ ^[0-9]+$ ]] && [ "$OLD_ID" -gt 0 ]; then
          REPLACE_ARGS+=(--replace-id="$OLD_ID")
        fi
      fi

      # Show a native KDE Plasma notification with clickable action buttons.
      # The desktop-entry hint links to nixos-config-updater.desktop so Plasma 6
      # keeps the notification in the tray history & badge (instead of hiding it
      # under @other). --wait blocks until the user clicks an action or dismisses it.
      ACTION=""
      LINE_NUM=0
      while IFS= read -r line; do
        LINE_NUM=$((LINE_NUM + 1))
        if [ "$LINE_NUM" -eq 1 ] && [[ "$line" =~ ^[0-9]+$ ]]; then
          printf '%s\n' "$line" > "$ID_FILE"
        elif [ -n "$line" ]; then
          ACTION="$line"
        fi
      done < <(
        notify-send \
          --print-id \
          --app-name="NixOS Config Updater" \
          --icon="system-software-update" \
          --hint="string:desktop-entry:nixos-config-updater" \
          --urgency=normal \
          --wait \
          --action="rebuild=Pull & Rebuild" \
          --action="dismiss=Later" \
          "''${REPLACE_ARGS[@]}" \
          "NixOS config update available" \
          "$BODY" || true
      )

      if [ "$ACTION" = "rebuild" ]; then
        # Launch Konsole in its own transient user unit so it survives if
        # nixos-config-check.service exits or is restarted on a later wakeup.
        systemd-run --user --no-block --description="NixOS Config Pull & Rebuild" -- \
          konsole -e "${rebuildScript}/bin/nixos-pull-and-rebuild" "$REPO_DIR" "$BRANCH" "${flakeHost}"
      fi
    '';
  };

  wakeupWatcherScript = pkgs.writeShellApplication {
    name = "nixos-wakeup-update-watcher";
    runtimeInputs = with pkgs; [ coreutils dbus systemd ];
    text = ''
      set -euo pipefail

      # Listen on the system D-Bus for systemd-logind PrepareForSleep signals.
      # PrepareForSleep(false) fires whenever the machine wakes from suspend/hibernate.
      dbus-monitor --system "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" | \
      while IFS= read -r line; do
        if [[ "$line" == *"boolean false"* ]]; then
          # Give NetworkManager a few seconds to notice resume and reconnect Wi-Fi.
          sleep 5
          systemctl --user restart --no-block nixos-config-check.service || true
        fi
      done
    '';
  };
in
{
  home.packages = [
    checkScript
    rebuildScript
  ];

  # Register a .desktop entry so KDE Plasma 6 recognizes notifications from
  # nixos-check-updates as a real application (enabling Notification Tray
  # history, badge count, and System Settings -> Notifications controls).
  # Note: Plasma 6 ignores NoDisplay=true entries in notification matching,
  # so keeping it visible also lets you trigger Pull & Rebuild from Kickoff/KRunner.
  xdg.desktopEntries.nixos-config-updater = {
    name = "NixOS Config Updater";
    comment = "Check and apply NixOS configuration updates";
    icon = "system-software-update";
    exec = "${pkgs.kdePackages.konsole}/bin/konsole -e ${rebuildScript}/bin/nixos-pull-and-rebuild";
    terminal = false;
    categories = [ "System" ];
  };

  # On-demand check service (triggered on login/restart and on wakeup).
  systemd.user.services.nixos-config-check = {
    Unit = {
      Description = "Check NixOS config repository for upstream updates";
      After = [ "graphical-session.target" "network-online.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${checkScript}/bin/nixos-check-updates";
    };
  };

  # Trigger once shortly after logging into KDE Plasma (covers reboot/restart).
  systemd.user.timers.nixos-config-check-boot = {
    Unit = {
      Description = "Check NixOS config for updates after login/restart";
      PartOf = [ "graphical-session.target" ];
    };
    Timer = {
      OnActiveSec = "20s";
      Unit = "nixos-config-check.service";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Lightweight D-Bus listener that triggers a check on suspend/hibernate wakeup.
  systemd.user.services.nixos-config-wakeup-watcher = {
    Unit = {
      Description = "Trigger NixOS config update check on system wakeup";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${wakeupWatcherScript}/bin/nixos-wakeup-update-watcher";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
