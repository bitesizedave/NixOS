# NixOS configuration for Desktop (NVIDIA)
# Shared OS, KDE Plasma 6, packages, and Home Manager settings live in
# modules/common.nix and modules/home-common.nix.

{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "nixos";

  # --- GPU: NVIDIA ---
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
  };

  # --- Auto-login ---
  services.displayManager.autoLogin = {
    enable = true;
    user = "dave";
  };

  programs.gamemode.enable = true;
}
