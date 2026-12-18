{ ... }:

{
  programs.git = {
    enable = true;

    settings = {
      user.name = "Krystian Włodek";
      user.email = "krycha1248@gmail.com";
      init.defaultBranch = "main";
      pull.rebase = true;
      rerere.enabled = true;
      merge.conflictstyle = "zdiff3";
      diff.algorithm = "histogram";
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      side-by-side = true;
      line-numbers = true;
      navigate = true;
      syntax-theme = "ansi";
    };
  };

  programs.lazygit = {
    enable = true;
  };

  programs.gh = {
    enable = true;

    gitCredentialHelper = {
      enable = true;
    };
  };
}
