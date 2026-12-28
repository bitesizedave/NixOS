{ config, pkgs, ... }:

let
  minecraftBackupScript = pkgs.writeShellApplication {
    name = "minecraft-worlds-backup";
    runtimeInputs = with pkgs; [ coreutils findutils gawk gnutar gzip procps ];
    text = ''
      set -euo pipefail

      WORLDS_DIR="$HOME/.local/share/mcpelauncher/games/com.mojang/minecraftWorlds"
      DRIVE_DIR="$HOME/GoogleDrive/Minecraft"
      SNAPSHOT_DIR="$DRIVE_DIR/snapshots"
      HASH_FILE="$DRIVE_DIR/.last_backup.sha256"
      RETENTION_DAYS=30

      if [ ! -d "$WORLDS_DIR" ]; then
        echo "Minecraft worlds directory not found ($WORLDS_DIR); skipping."
        exit 0
      fi

      if pgrep -x mcpelauncher-client >/dev/null 2>&1; then
        echo "Minecraft (mcpelauncher-client) is currently running; skipping backup to avoid mid-write corruption."
        exit 0
      fi

      mkdir -p "$SNAPSHOT_DIR"

      # Compute a deterministic SHA-256 fingerprint over all relative paths and file contents.
      CURRENT_HASH="$(
        cd "$WORLDS_DIR"
        find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum | sha256sum | awk '{print $1}'
      )"

      if [ -z "$CURRENT_HASH" ]; then
        echo "No world files found in $WORLDS_DIR; skipping."
        exit 0
      fi

      if [ -f "$HASH_FILE" ] && [ "$(cat "$HASH_FILE")" = "$CURRENT_HASH" ]; then
        echo "No changes detected in Minecraft worlds ($CURRENT_HASH); skipping backup."
        exit 0
      fi

      TIMESTAMP="$(date +%Y-%m-%d_%H%M%S)"
      HOST="$(uname -n)"
      ARCHIVE="$SNAPSHOT_DIR/minecraft-worlds-''${HOST}-''${TIMESTAMP}.tar.gz"
      TMP_ARCHIVE="$ARCHIVE.tmp"

      tar -czf "$TMP_ARCHIVE" -C "$(dirname "$WORLDS_DIR")" "$(basename "$WORLDS_DIR")"
      mv "$TMP_ARCHIVE" "$ARCHIVE"
      printf '%s\n' "$CURRENT_HASH" > "$HASH_FILE"

      echo "Created snapshot: $ARCHIVE (sha256: $CURRENT_HASH)"

      # Prune snapshots older than RETENTION_DAYS, always keeping the snapshot just created.
      find "$SNAPSHOT_DIR" -maxdepth 1 -name 'minecraft-worlds-*.tar.gz' -type f -mtime +"$RETENTION_DAYS" ! -samefile "$ARCHIVE" -delete
    '';
  };
in
{
  home.username = "dave";
  home.homeDirectory = "/home/dave";

  nixpkgs.config.allowUnfree = true;

  home.stateVersion = "25.05";

  home.packages = [
    minecraftBackupScript
  ];

  home.file = { };

  home.sessionVariables = { };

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

  programs = {
    home-manager.enable = true;
    direnv = {
      enable = true;
      enableBashIntegration = true;
      nix-direnv.enable = true;
    };
  };
}
