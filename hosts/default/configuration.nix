# Default host template.
# Shared OS, KDE Plasma 6, packages, and Home Manager settings live in
# modules/common.nix and modules/home-common.nix.

{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "nixos";
}
