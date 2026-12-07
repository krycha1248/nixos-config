{ pkgs, ... }:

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

    (gimagereader.override {
      tesseract = tesseract.override {
        enableLanguages = [
          "eng"
          "pol"
          "osd"
        ];
      };
    })

    veracrypt
    openjdk21
    arduino-ide
    texstudio
  ];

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
