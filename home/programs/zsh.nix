{ config, lib, pkgs, ... }:

{
  home.packages = [
    pkgs.zsh-powerlevel10k
  ];

  home.file.".p10k.zsh".source = ../config/zsh/p10k.zsh;

  programs.eza = {
    enable = true;
    enableZshIntegration = true;
    icons = "auto";
    git = true;
    extraOptions = [
      "--group-directories-first"
      "--header"
      "--color-scale=all"
      "--hyperlink"
      "--smart-group"
      "--git-repos"
    ];
  };

  programs.zsh = {
    enable = true;

    enableCompletion = true;

    autosuggestion = {
      enable = true;
      strategy = [ "history" ];
      highlight = "fg=245";
    };

    syntaxHighlighting = {
      enable = true;
      highlighters = [ "main" ];
    };

    oh-my-zsh = {
      enable = true;

      theme = "powerlevel10k/powerlevel10k";

      custom = "${pkgs.zsh-powerlevel10k}/share/zsh/themes";

      plugins = [
        "git"
        "docker"
        "docker-compose"
        "colored-man-pages"
        "vi-mode"
      ];
    };

    shellAliases = lib.mkMerge [
      {
        # ------------------------------------------------------------
        # Files
        # ------------------------------------------------------------

        l = "eza -la";
      }
      (lib.mkIf (config.home.username == "krystian") {
        # ------------------------------------------------------------
        # NixOS (nh)
        # ------------------------------------------------------------

        ns = "nh os switch ~/nixos";
        nt = "nh os test ~/nixos";
        nb = "nh os boot ~/nixos";

        # ------------------------------------------------------------
        # Flake
        # ------------------------------------------------------------

        nfu = "nix flake update --flake ~/nixos";
        nfc = "nix flake check --flake ~/nixos";

        # ------------------------------------------------------------
        # Update + rebuild
        # ------------------------------------------------------------

        nsu = "nh os switch --update ~/nixos";
        nbu = "nh os boot --update ~/nixos";

        # ------------------------------------------------------------
        # Garbage collection
        # ------------------------------------------------------------

        ngc = "nh clean all --keep 5";
      })
    ];

    initContent = lib.mkMerge [
      (lib.mkOrder 500 ''
        ZSH_DISABLE_COMPFIX=true

        ENABLE_CORRECTION="true"

        COMPLETION_WAITING_DOTS="true"

        export SPROMPT="Correct $fg[red]%R$reset_color to $fg[green]%r$reset_color? [Yes, No, Abort, Edit] "
      '')

      (lib.mkOrder 1000 ''
        [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

        ${lib.optionalString (config.home.username == "krystian") ''
          _nixos_cowsay_once() {
            add-zsh-hook -d precmd _nixos_cowsay_once
            cowsay "Deploying directly to production builds character."
            echo
          }
          add-zsh-hook precmd _nixos_cowsay_once
        ''}
      '')
    ];
  };
}
