{ lib, host, ... }:
{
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
      "org.blender.Blender"
      "com.valvesoftware.Steam"
    ];
  };
}
