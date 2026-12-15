# Work profile, sets up a dev environment
{ lib, pkgs, host, ... }:
{
  imports = [
    ./setup.nix
    ./ai.nix
    ./programs/zsh.nix
    ./programs/vim.nix
    ./programs/git.nix
  ] ++ lib.optional host.gui ./gui.nix;

  home.username = host.username;
  home.homeDirectory = host.homeDirectory;
  home.stateVersion = "26.05";

  # Non-NixOS integration (XDG_DATA_DIRS, desktop entries, etc.).
  targets.genericLinux.enable = true;
  programs.home-manager.enable = true;

  home.packages = with pkgs; [
    claude-code
    gh
    ansible
    gitleaks
    shellcheck
    (python3.withPackages (ps: [ ps.pip ]))
  ];

  home.sessionPath = [ "$HOME/.local/bin" ];

  xdg.configFile."nix/nix.conf".text = ''
    experimental-features = nix-command flakes
  '';
}
