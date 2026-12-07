{ config, ... }:

{
  imports = [
    ./desktop/hyprland.nix
    ./desktop/theming.nix
    ./desktop/wallpaper.nix
    ./programs/desktop.nix
    ./services/desktop.nix
  ];

  # ------------------------------------------------------------
  # XDG user directories
  # ------------------------------------------------------------

  xdg.userDirs = {
    enable = true;
    createDirectories = true;

    desktop =
      "${config.home.homeDirectory}/Desktop";

    documents =
      "${config.home.homeDirectory}/Documents";

    download =
      "${config.home.homeDirectory}/Downloads";

    music =
      "${config.home.homeDirectory}/Music";

    pictures =
      "${config.home.homeDirectory}/Pictures";

    publicShare =
      "${config.home.homeDirectory}/Public";

    templates =
      "${config.home.homeDirectory}/Templates";

    videos =
      "${config.home.homeDirectory}/Videos";
  };

  # ------------------------------------------------------------
  # Polkit
  # ------------------------------------------------------------

  services.polkit-gnome = {
    enable = true;
  };

  # ------------------------------------------------------------
  # Home Manager
  # ------------------------------------------------------------

  home.stateVersion = "26.05";
}
