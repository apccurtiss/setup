{ ... }:
{
  programs.git = {
    enable = true;
    settings = {
      init.defaultBranch = "main";
    };
    includes = [{ path = "~/.config/setup/identity.gitconfig"; }];
  };
}
