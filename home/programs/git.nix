{ ... }:
{
  programs.git = {
    enable = true;
    settings = {
      init.defaultBranch = "main";
      core.editor = "vim";
    };
    includes = [{ path = "~/.config/setup/identity.gitconfig"; }];
  };
}
