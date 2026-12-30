{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    synatudor.url = "github:lew/nixos-06cb-00be-fingerprint-sensor";
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      mkHost = hostName: hostModules: nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; flakeHost = hostName; };
        modules = [
          inputs.home-manager.nixosModules.default
          inputs.nix-flatpak.nixosModules.nix-flatpak
          ./modules/common.nix
        ] ++ hostModules;
      };
    in
    {
      nixosConfigurations = {
        default = mkHost "default" [
          ./hosts/default/configuration.nix
        ];

        desktop = mkHost "desktop" [
          ./hosts/desktop/configuration.nix
        ];

        dell_laptop = mkHost "dell_laptop" [
          ./hosts/dell_laptop/configuration.nix
        ];

        flex5 = mkHost "flex5" [
          ./hosts/flex5/configuration.nix
          inputs.synatudor.nixosModules.default
        ];
      };
    };
}
