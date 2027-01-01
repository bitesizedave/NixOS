# Shared parent NixOS configuration imported by all hosts.
# Machine-specific settings (hardware, hostname, GPU drivers, laptop power,
# extra users, etc.) belong in hosts/<host>/configuration.nix.

{ config, pkgs, lib, inputs, flakeHost ? "default", ... }:

{
  # --- Bootloader ---
  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  # --- Networking, Locale & Time ---
  networking.networkmanager.enable = true;

  time.timeZone = "America/Los_Angeles";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # --- Graphics & Firmware ---
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # --- Bluetooth ---
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = lib.mkDefault false;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };

  # --- Desktop: KDE Plasma 6 on Wayland ---
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.desktopManager.plasma6.enable = true;

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # --- Printing ---
  services.printing.enable = true;

  # --- Audio: PipeWire ---
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # --- Nix & Flakes ---
  nixpkgs.config.allowUnfree = true;
  nixpkgs.overlays = [
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyFinal: pyPrev: {
          # Workaround: fastmcp 3.4.7 fails test_storage_data_structure in current nixos-unstable
          fastmcp = pyPrev.fastmcp.overridePythonAttrs (_: {
            doCheck = false;
          });
        })
      ];
    })
  ];
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };
  programs.nh = {
    enable = true;
    clean.enable = true;
    flake = lib.mkDefault "/home/dave/NixOS";
  };

  # --- Shell / Dev Tools ---
  programs.direnv.enable = true;
  programs.git.enable = true;
  programs.nix-ld.enable = true;

  # --- Home Manager ---
  home-manager = {
    extraSpecialArgs = { inherit inputs flakeHost; };
    sharedModules = [
      inputs.plasma-manager.homeModules.plasma-manager
    ];
    users."dave" = import ./home-common.nix;
  };

  # --- Gaming & Flatpak ---
  services.flatpak = {
    enable = true;
    packages = [
      "io.mrarm.mcpelauncher"    # Minecraft Bedrock Launcher (Flathub)
      "com.modrinth.ModrinthApp" # Minecraft Java Launcher & Mod Manager (Flathub)
    ];
  };
  programs.steam = {
    enable = true;
    gamescopeSession.enable = true;
  };
  hardware.steam-hardware.enable = true; # Steam Controller udev rules

  # --- User ---
  users.users.dave = {
    isNormalUser = true;
    description = "dave";
    extraGroups = [ "networkmanager" "wheel" ];
  };

  # --- Shared Baseline Packages (propagated from flex5) ---
  environment.systemPackages = with pkgs; [
    # Browsers & Password Manager
    (google-chrome.override {
      commandLineArgs = [
        "--enable-features=Glic" # Enable Ask Gemini (Glic), disabled by default on Linux
      ];
    })
    bitwarden-desktop

    # Desktop Apps
    kdePackages.filelight
    kdePackages.gwenview
    kdePackages.kcalc
    kdePackages.ark
    vlc
    flameshot
    discord

    # CLI / Sync / Sandboxing
    vim
    rclone
    jq
    yq
    fzf
    bat
    nodejs
    bubblewrap
    antigravity-ide
    mcp-nixos

    # Gaming helper (Minecraft launchers managed via services.flatpak.packages above)
    protonup-qt
  ];

  # Match this to the NixOS release you install from (never change on upgrades)
  system.stateVersion = lib.mkDefault "25.05";
}
