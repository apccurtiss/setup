# Imported only when a desktop session is detected (not on servers or WSL).
{ config, pkgs, host, ... }:
let
  link = path: config.lib.file.mkOutOfStoreSymlink "${host.setupDir}/${path}";
in
{
  imports = [ ./flatpak.nix ];

  home.packages = [ pkgs.libnotify ];

  programs.vscode = {
    enable = true;
    mutableExtensionsDir = true;
    profiles.default.extensions = with pkgs.vscode-extensions; [
    ];
  };

  # Written by VSCode's settings UI, so linked into the repo instead of generated.
  xdg.configFile."Code/User/settings.json".source = link "config/vscode/settings.json";
  xdg.configFile."Code/User/keybindings.json".source = link "config/vscode/keybindings.json";
}
