{ pkgs, ... }:

{
  home.packages = with pkgs; [
    (pkgs.bottles.override { removeWarningPopup = true; })
    supertux
    supertuxkart
  ];
}
