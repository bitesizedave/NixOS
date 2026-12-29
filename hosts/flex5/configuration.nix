# NixOS configuration for Lenovo IdeaPad Flex 5 14ARE05 (81X2)
# Shared OS, KDE Plasma 6, packages, and Home Manager settings live in
# modules/common.nix and modules/home-common.nix.

{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # --- Kernel & Hostname ---
  boot.kernelPackages = pkgs.linuxPackages_latest;
  networking.hostName = "flex5";

  # --- Hardware: IdeaPad Flex 5 14ARE05 (AMD Ryzen 4000 / 2-in-1) ---
  hardware.cpu.amd.updateMicrocode = true;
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
  # Synaptics Tudor (06cb:00be) sensor driver via nixos-06cb-00be-fingerprint-sensor
  services.synaptics-tudor-fingerprint.enable = true;
  services.fprintd.enable = true;
  security.pam.services = {
    sddm.fprintAuth = true;
    sudo.fprintAuth = true;
  };
}
