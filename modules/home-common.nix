# Shared parent Home Manager configuration for user `dave` across all hosts.
# Manages KDE Plasma 6 layout, color scheme, settings (via plasma-manager),
# shell tools, and Minecraft Bedrock backup/sync services.

{ config, pkgs, lib, ... }:

let
  minecraftBackupScript = pkgs.writeShellApplication {
    name = "minecraft-worlds-backup";
    runtimeInputs = with pkgs; [ coreutils findutils gawk gnused gnutar gzip procps ];
    text = ''
      set -euo pipefail

      WORLDS_DIR="$HOME/.var/app/io.mrarm.mcpelauncher/data/mcpelauncher/games/com.mojang/minecraftWorlds"
      DRIVE_DIR="$HOME/GoogleDrive/Minecraft"
      SNAPSHOT_DIR="$DRIVE_DIR/snapshots"
      HASH_FILE="$DRIVE_DIR/.world_hashes.tsv"
      RETENTION_DAYS=30

      if [ ! -d "$WORLDS_DIR" ]; then
        echo "Minecraft worlds directory not found ($WORLDS_DIR); skipping."
        exit 0
      fi

      if pgrep -f '[m]cpelauncher-client' >/dev/null 2>&1; then
        echo "Minecraft (mcpelauncher-client) is currently running; skipping backup to avoid mid-write corruption."
        exit 0
      fi

      mkdir -p "$SNAPSHOT_DIR"

      declare -A OLD_HASHES=()
      if [ -f "$HASH_FILE" ]; then
        while IFS=$'\t' read -r wid whash; do
          [ -n "$wid" ] && OLD_HASHES["$wid"]="$whash"
        done < "$HASH_FILE"
      fi

      TIMESTAMP="$(date +%Y-%m-%d_%H%M%S)"
      HOST="$(uname -n)"
      TMP_HASH_FILE="$HASH_FILE.tmp"
      : > "$TMP_HASH_FILE"

      CHANGED_COUNT=0
      TOTAL_COUNT=0

      shopt -s nullglob
      for WORLD_PATH in "$WORLDS_DIR"/*; do
        [ -d "$WORLD_PATH" ] || continue
        WORLD_ID="$(basename "$WORLD_PATH")"
        TOTAL_COUNT=$((TOTAL_COUNT + 1))

        CURRENT_HASH="$(
          cd "$WORLD_PATH"
          find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum | sha256sum | awk '{print $1}'
        )"

        if [ -z "$CURRENT_HASH" ]; then
          continue
        fi

        printf '%s\t%s\n' "$WORLD_ID" "$CURRENT_HASH" >> "$TMP_HASH_FILE"

        if [ "''${OLD_HASHES[$WORLD_ID]:-}" = "$CURRENT_HASH" ]; then
          continue
        fi

        WORLD_NAME="$WORLD_ID"
        if [ -f "$WORLD_PATH/levelname.txt" ]; then
          RAW_NAME="$(head -n 1 "$WORLD_PATH/levelname.txt" | tr -d '\r\n')"
          [ -n "$RAW_NAME" ] && WORLD_NAME="$RAW_NAME"
        fi

        SAFE_NAME="$(printf '%s' "$WORLD_NAME" | tr -cs 'A-Za-z0-9._-' '_' | sed 's/^_//; s/_$//' | cut -c1-40)"
        SAFE_ID="$(printf '%s' "$WORLD_ID" | tr -cs 'A-Za-z0-9._-' '_' | cut -c1-12)"
        [ -n "$SAFE_NAME" ] || SAFE_NAME="world"

        ARCHIVE="$SNAPSHOT_DIR/''${SAFE_NAME}_''${SAFE_ID}-''${HOST}-''${TIMESTAMP}.tar.gz"
        TMP_ARCHIVE="$ARCHIVE.tmp"

        tar -czf "$TMP_ARCHIVE" -C "$WORLDS_DIR" "$WORLD_ID"
        mv "$TMP_ARCHIVE" "$ARCHIVE"

        echo "Backed up changed world '$WORLD_NAME' ($WORLD_ID) -> $ARCHIVE"
        CHANGED_COUNT=$((CHANGED_COUNT + 1))
      done

      mv "$TMP_HASH_FILE" "$HASH_FILE"

      if [ "$CHANGED_COUNT" -eq 0 ]; then
        echo "No changes detected across $TOTAL_COUNT Minecraft worlds; skipping snapshots."
      else
        echo "Created $CHANGED_COUNT per-world snapshot(s) out of $TOTAL_COUNT worlds."
      fi

      # Prune per-world snapshots older than RETENTION_DAYS.
      find "$SNAPSHOT_DIR" -maxdepth 1 -name '*.tar.gz' -type f -mtime +"$RETENTION_DAYS" -delete
    '';
  };

  minecraftSyncScript = pkgs.writeShellApplication {
    name = "minecraft-worlds-sync";
    runtimeInputs = with pkgs; [ coreutils gnugrep procps rclone ];
    text = ''
      set -euo pipefail

      WORLDS_DIR="$HOME/.var/app/io.mrarm.mcpelauncher/data/mcpelauncher/games/com.mojang/minecraftWorlds"
      DRIVE_DIR="$HOME/GoogleDrive/Minecraft"
      STATE_DIR="$HOME/.local/state/minecraft-worlds-sync"
      INIT_MARKER="$STATE_DIR/bisync-initialized"

      if pgrep -f '[m]cpelauncher-client' >/dev/null 2>&1; then
        echo "Minecraft (mcpelauncher-client) is currently running; skipping sync to avoid mid-write corruption."
        exit 0
      fi

      if ! rclone listremotes 2>/dev/null | grep -qx 'gdrive:'; then
        echo "rclone remote 'gdrive:' is not configured yet. Run 'rclone config' first; skipping sync."
        exit 0
      fi

      mkdir -p "$WORLDS_DIR" "$DRIVE_DIR" "$STATE_DIR"
      rclone mkdir gdrive:Minecraft/minecraftWorlds
      rclone mkdir gdrive:Minecraft/Backups

      EXTRA_ARGS=()
      if [ ! -f "$INIT_MARKER" ] || [ "''${1:-}" = "--resync" ]; then
        echo "Running initial rclone bisync (--resync)..."
        EXTRA_ARGS+=(--resync)
      fi

      rclone bisync "$WORLDS_DIR" gdrive:Minecraft/minecraftWorlds \
        --create-empty-src-dirs \
        --conflict-resolve newer \
        --conflict-loser num \
        "''${EXTRA_ARGS[@]}"

      rclone bisync "$DRIVE_DIR" gdrive:Minecraft/Backups \
        --create-empty-src-dirs \
        --conflict-resolve newer \
        --conflict-loser num \
        "''${EXTRA_ARGS[@]}"

      touch "$INIT_MARKER"
      echo "Minecraft worlds and backups synced with Google Drive."
    '';
  };
in
{
  imports = [
    ./update-checker.nix
  ];

  home.username = "dave";
  home.homeDirectory = "/home/dave";

  nixpkgs.config.allowUnfree = true;

  home.stateVersion = lib.mkDefault "25.05";

  home.packages = [
    minecraftBackupScript
    minecraftSyncScript
  ];

  # --- KDE Plasma 6 Declarative Layout, Color Scheme & Settings ---
  # Edit here once and rebuild on any machine to keep Plasma in sync.
  programs.plasma = {
    enable = true;

    # Theme & Color Scheme (matches current flex5 Breeze Light setup)
    workspace = {
      lookAndFeel = "org.kde.breeze.desktop";
      colorScheme = "BreezeLight";
    };

    # Floating Bottom Panel & Pinned Apps (matches current flex5 layout)
    panels = [
      {
        location = "bottom";
        floating = true;
        height = 46;
        widgets = [
          "org.kde.plasma.kickoff"
          "org.kde.plasma.pager"
          {
            iconTasks = {
              launchers = [
                "applications:systemsettings.desktop"
                "preferred://filemanager"
                "preferred://browser"
                "applications:org.kde.konsole.desktop"
                "applications:antigravity-ide.desktop"
                "applications:io.mrarm.mcpelauncher.desktop"
                "applications:org.kde.kwrite.desktop"
              ];
            };
          }
          "org.kde.plasma.marginsseparator"
          "org.kde.plasma.systemtray"
          "org.kde.plasma.digitalclock"
          "org.kde.plasma.showdesktop"
        ];
      }
    ];

    # Shared KDE app & desktop settings
    configFile = {
      kdeglobals = {
        General.BrowserApplication = "google-chrome.desktop";
      };
      dolphinrc = {
        MainWindow.MenuBar = "Disabled";
      };
    };
  };

  # --- Minecraft Bedrock Backup & Google Drive Sync ---
  systemd.user.services.minecraft-worlds-backup = {
    Unit = {
      Description = "Daily change-detected snapshot of Minecraft Bedrock worlds to Google Drive";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${minecraftBackupScript}/bin/minecraft-worlds-backup";
    };
  };

  systemd.user.timers.minecraft-worlds-backup = {
    Unit = {
      Description = "Run daily Minecraft Bedrock worlds snapshot";
    };
    Timer = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  systemd.user.services.minecraft-worlds-sync = {
    Unit = {
      Description = "Two-way rclone bisync of Minecraft Bedrock worlds and backups with Google Drive";
      After = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${minecraftSyncScript}/bin/minecraft-worlds-sync";
    };
  };

  systemd.user.timers.minecraft-worlds-sync = {
    Unit = {
      Description = "Periodically sync Minecraft Bedrock worlds and backups with Google Drive";
    };
    Timer = {
      OnBootSec = "2m";
      OnUnitActiveSec = "15m";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  programs = {
    home-manager.enable = true;
    direnv = {
      enable = true;
      enableBashIntegration = true;
      nix-direnv.enable = true;
    };
  };
}
