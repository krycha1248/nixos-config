{ pkgs, ... }:

{
  programs.thunar = {
    enable = true;
    plugins = [
      pkgs.thunar-archive-plugin
    ];
  };
  programs.xfconf.enable = true;

  environment.systemPackages = with pkgs; [
    file-roller
    unrar
  ];

  services.gvfs.enable = true;
  services.tumbler.enable = true;
}
