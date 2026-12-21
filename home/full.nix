# Personal profile: everything in `work` plus personal apps and accounts.
{ config, lib, pkgs, host, ... }:
{
  imports = [ ./work.nix ];

  services.syncthing.enable = true;

  home.packages = lib.optionals host.gui [ pkgs.krita pkgs.obsidian pkgs.darktable pkgs.inkscape ];

  # Launcher. Its settings UI writes settings.json, so that file is linked into the repo.
  programs.vicinae = lib.mkIf host.gui {
    enable = true;
    systemd = {
      enable = true;
      autoStart = true;
    };
  };
  xdg.configFile."vicinae/settings.json" = lib.mkIf host.gui {
    source = config.lib.file.mkOutOfStoreSymlink "${host.setupDir}/config/vicinae/settings.json";
  };

  # 1Password's SSH agent (desktop app only). If the socket is missing, ssh
  # warns and falls back to other keys.
  programs.ssh = lib.mkIf host.gui {
    enable = true;
    enableDefaultConfig = false;
    settings."*".IdentityAgent = "~/.1password/agent.sock";
  };
}
