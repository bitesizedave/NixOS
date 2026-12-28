# NixOS configuration for Lenovo IdeaPad Flex 5 14ARE05 (81X2)

{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # --- Boot & Kernel ---
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # --- Networking, Locale & Time ---
  networking.hostName = "flex5";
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

  # --- Hardware: IdeaPad Flex 5 14ARE05 (AMD Ryzen 4000 / 2-in-1) ---
  hardware.cpu.amd.updateMicrocode = true;
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = false;
      };
    };
  };
  hardware.sensor.iio.enable = true; # auto-rotate in tablet mode
  services.libinput.enable = true;   # touchpad & touchscreen

  # --- Power & Firmware ---
  services.power-profiles-daemon.enable = true;
  services.fwupd.enable = true;

  # --- Fingerprint Login ---
  # Note: Check `lsusb` after booting. If your reader is 06cb:00be (Synaptics),
  # you'll also need the `nixos-06cb-00be-fingerprint-sensor` flake driver.
  services.fprintd.enable = true;
  security.pam.services = {
    sddm.fprintAuth = true;
    sudo.fprintAuth = true;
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

  # --- Cron (used by rclone-ui scheduler) ---
  services.cron.enable = true;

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
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };
  programs.nh = {
    enable = true;
    clean.enable = true;
    flake = "/home/dave/NixOS";
  };

  # --- Shell / Dev Tools ---
  programs.direnv.enable = true;
  programs.git.enable = true;

  # --- Home Manager ---
  home-manager = {
    extraSpecialArgs = { inherit inputs; };
    users."dave" = import ./home.nix;
  };

  # --- Gaming ---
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

  # --- Curated Packages ---
  environment.systemPackages = with pkgs; [
    # Browsers & Password Manager
    google-chrome
    bitwarden-desktop

    # Desktop Apps
    kdePackages.filelight
    kdePackages.gwenview
    kdePackages.kcalc
    kdePackages.ark
    vlc
    flameshot
    discord
    (pkgs.symlinkJoin {
      name = "rclone-ui-wrapped";
      paths = [ rclone-ui ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/rclone-ui \
          --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
          --set WEBKIT_DISABLE_COMPOSITING_MODE 1
      '';
    })

    # CLI / Sync / Sandboxing
    vim
    rclone
    jq
    yq
    fzf
    bat
    bubblewrap
    antigravity-fhs

    # Minecraft Bedrock Launcher
    mcpelauncher-ui-qt
    mcpelauncher-client

    # Gaming helper
    protonup-qt
  ];

  # Match this to the NixOS release you install from (never change on upgrades)
  system.stateVersion = "25.05";
}
