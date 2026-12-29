{ config, ... }:

{
  imports = [
    ./common.nix

    ./programs/git.nix
    ./programs/zsh.nix
    ./programs/vim.nix

    ./programs/apps.nix
    ./programs/cli.nix
    ./programs/devops.nix
    ./programs/android.nix
    ./programs/media.nix
    ./programs/gaming.nix

    ./services/update-notifier.nix
  ];

  home.username = "krystian";
  home.homeDirectory = "/home/krystian";

  home.sessionVariables = {
    SSH_AUTH_SOCK = "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock";
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*".IdentityAgent = "~/.bitwarden-ssh-agent.sock";
  };
}
