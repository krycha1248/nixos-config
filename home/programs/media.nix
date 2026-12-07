{ config, pkgs, ... }:

{
  home.packages = with pkgs; [
    imv
    termusic
    spotify
    easyeffects
  ];

  programs.mpv = {
    enable = true;
    config = {
      hwdec = "auto-safe";
      vo = "gpu-next";
      gpu-context = "wayland";
      save-position-on-quit = true;
      keep-open = true;
      osd-font = "Inter";
      sub-font = "Inter";
    };
  };

  programs.obs-studio = {
    enable = true;

    plugins = with pkgs.obs-studio-plugins; [
      wlrobs
      obs-backgroundremoval
      obs-pipewire-audio-capture
    ];
  };
}
