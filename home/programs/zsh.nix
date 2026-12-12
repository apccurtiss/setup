{ pkgs, ... }:
{
  programs.zsh = {
    enable = true;
    history = {
      size = 50000;
      save = 50000;
      share = true;
      ignoreDups = true;
    };

    # Nix's profile script isn't sourced by every distro's zsh startup files.
    envExtra = ''
      if [ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]; then
        . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
      fi
    '';

    initContent = ''
      fpath+=(${pkgs.pure-prompt}/share/zsh/site-functions)
      autoload -U promptinit && promptinit
      prompt pure
    '';
  };
}
