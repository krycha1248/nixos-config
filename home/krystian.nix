{ ... }:

{
  imports = [
    ./common.nix

    ./programs/git.nix
    ./programs/gh.nix
    ./programs/zsh.nix
    ./programs/vim.nix
    ./programs/udiskie.nix

    ./programs/apps.nix
    ./programs/cli.nix
    ./programs/devops.nix
    ./programs/android.nix
    ./programs/media.nix
    ./programs/gaming.nix
  ];

  home.username = "krystian";
  home.homeDirectory = "/home/krystian";
}
