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
    wayland-utils
    wl-clipboard
    (texlive.withPackages (ps: with ps; [
      scheme-medium
      collection-langpolish
      collection-latexextra
      collection-fontsrecommended
      newtx
      fontaxes
      biber
    ]))

    #(ocrmypdf.override {
    #  tesseract = tesseract.override {
    #    enableLanguages = [
    #      "eng"
    #      "pol"
    #      "osd"
    #    ];
    #  };
    #})
  ];
}
