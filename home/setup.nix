# The `setup` CLI and the daily "config is behind" check.
{ config, lib, pkgs, host, ... }:
let
  # Runs the script from the checkout, so CLI edits apply without a rebuild.
  setup = pkgs.writeShellScriptBin "setup" ''
    exec ${host.setupDir}/bin/setup "$@"
  '';
in
{
  home.packages = [ setup ];
  home.sessionVariables.SETUP_DIR = host.setupDir;

  systemd.user.services.setup-check = lib.mkIf host.gui {
    Unit.Description = "Notify when ~/.setup is behind the stable branch";
    Service = {
      Type = "oneshot";
      Environment = "PATH=${config.home.profileDirectory}/bin:/usr/local/bin:/usr/bin:/bin";
      ExecStart = "${setup}/bin/setup status --notify";
    };
  };

  systemd.user.timers.setup-check = lib.mkIf host.gui {
    Unit.Description = "Daily check for setup config updates";
    Timer = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "1h";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
