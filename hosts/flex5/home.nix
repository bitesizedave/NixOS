{ config, pkgs, ... }:

{
  home.username = "dave";
  home.homeDirectory = "/home/dave";

  nixpkgs.config.allowUnfree = true;

  home.stateVersion = "25.05";

  home.packages = [ ];

  home.file = { };

  home.sessionVariables = { };

  programs = {
    home-manager.enable = true;
    direnv = {
      enable = true;
      enableBashIntegration = true;
      nix-direnv.enable = true;
    };
  };
}
