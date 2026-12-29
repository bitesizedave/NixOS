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

  # --- Power, Battery Saving & Firmware ---
  services.power-profiles-daemon.enable = false; # conflicts with TLP
  services.tlp = {
    enable = true;
    settings = {
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 0;
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "low-power";
    };
  };
  powerManagement.powertop.enable = true;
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
