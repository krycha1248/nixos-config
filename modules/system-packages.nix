{ config, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    sbctl
    killall
    cifs-utils
    curl
    nettools
    bind
    wget
    usbutils
    unzip
    zip
    _7zz
    alsa-utils
  ];
}
