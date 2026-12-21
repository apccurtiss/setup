{ config, lib, host, ... }:
{
  # Some of these apps can be quite large.
  # Run in the background to avoid blocking.
  systemd.user.services.flatpak-managed-install.Service.Type = lib.mkForce "exec";

  # Put Flatpak's exported .desktop files on XDG_DATA_DIRS so they appear in the
  # app menu. Flatpak's own hook (/etc/profile.d/flatpak.sh) is sh-only, and
  # Plasma takes its environment from the zsh login shell, which never reads it.
  xdg.systemDirs.data = [
    "${config.xdg.dataHome}/flatpak/exports/share"
    "/var/lib/flatpak/exports/share"
  ];

  services.flatpak = {
    enable = true;
    remotes = [{
      name = "flathub";
      location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
    }];

    packages = [
      # work packages
    ] ++ lib.optionals (host.profile == "full") [
      "us.zoom.Zoom"
      "com.discordapp.Discord"
      "org.signal.Signal"
      "org.blender.Blender"
      "com.valvesoftware.Steam"
    ];
  };
}
