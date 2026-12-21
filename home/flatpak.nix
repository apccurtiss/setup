{ lib, host, ... }:
{
  # Some of these apps can be quite large.
  # Run in the background to avoid blocking.
  systemd.user.services.flatpak-managed-install.Service.Type = lib.mkForce "exec";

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
