{ pkgs, ... }:

let
  tesseractPolEng = pkgs.tesseract.override {
    enableLanguages = [
      "eng"
      "pol"
      "osd"
    ];
  };
in
{
  home.packages = with pkgs; [
    google-chrome
    vscode
    thunderbird
    teams-for-linux
    libreoffice
    discord
    gimp
    winbox
    (kodi-wayland.withPackages (kodiPkgs: with kodiPkgs; [
      inputstream-adaptive
    ]))
    simple-scan
    onlyoffice-desktopeditors
    gimagereader
    tesseractPolEng

    veracrypt
    openjdk21
    arduino-ide
    texstudio
  ];

  home.sessionVariables = {
    TESSDATA_PREFIX = "${tesseractPolEng}/share/tessdata";
  };

  programs.zathura = {
    enable = true;
    options = {
      selection-clipboard = "clipboard";
      recolor = false;
      recolor-keephue = true;
      adjust-open = "width";
      scroll-step = 60;
    };
    mappings = {
      "<C-r>" = "recolor";
    };
  };
}
