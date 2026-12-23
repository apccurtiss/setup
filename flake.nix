{
  description = "Cross-device environment setup";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
  };

  outputs = { nixpkgs, home-manager, nix-flatpak, ... }:
    let
      # Host facts come from `bin/setup` via environment variables and need
      # `--impure`. In pure evaluation (`nix flake check`) the defaults apply.
      env = name: default:
        let v = builtins.getEnv name; in if v == "" then default else v;

      system = env "SETUP_SYSTEM" "x86_64-linux";

      host = profile: {
        inherit profile;
        username = env "SETUP_USER" "user";
        homeDirectory = env "SETUP_HOME" "/home/user";
        setupDir = env "SETUP_DIR" "/home/user/.setup";
        gui = env "SETUP_GUI" "0" == "1";
        wsl = env "SETUP_WSL" "0" == "1";
      };

      # Machine-local trial module: never committed, so it never syncs.
      # Absent in pure evaluation (SETUP_HOME unset) and on machines without one.
      localModule =
        let home = env "SETUP_HOME" ""; path = home + "/.config/setup/local.nix";
        in if home != "" && builtins.pathExists path then [ (/. + path) ] else [ ];

      mkHome = profile: home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };
        extraSpecialArgs.host = host profile;
        modules = [
          nix-flatpak.homeManagerModules.nix-flatpak
          ./home/${profile}.nix
        ] ++ localModule;
      };

      forSystems = f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] f;
    in
    {
      homeConfigurations = {
        work = mkHome "work";
        full = mkHome "full";
      };

      # Pinned Home Manager CLI, used by `bin/setup` before Home Manager is installed.
      packages = forSystems (s: {
        home-manager = home-manager.packages.${s}.home-manager;
      });
    };
}
