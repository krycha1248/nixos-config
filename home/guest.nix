{ pkgs, ... }:

{
  imports = [
    ./common.nix
  ];

  home.username = "guest";
  home.homeDirectory = "/home/guest";

  home.packages = with pkgs; [
    google-chrome
  ];
}
