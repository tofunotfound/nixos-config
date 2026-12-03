{ config, lib, pkgs, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.brightnessctl.enable = lib.mkEnableOption "enable brightnessctl";
  options.systemSettings.default.enable = lib.mkEnableOption "enable default nix settings";
  options.systemSettings.tmux.enable = lib.mkEnableOption "enable tmux";

  config = lib.mkMerge
  [
    {
      documentation.nixos.enable = false;
      nix.settings.experimental-features = [ "nix-command" "flakes" ];
      nixpkgs.config.allowUnfree = true;

      programs.fish.enable = true;
      environment.systemPackages = with pkgs;
      [
        home-manager
        neovim
        p7zip
        btop
        git
      ];
      environment.variables.EDITOR = "nvim";
    }

    (lib.mkIf cfg.default.enable
    { nix.settings =
      { max-jobs = "auto";
        cores = 0;
        http-connections = 50;
        download-buffer-size = 536870912;

        #keep-outputs = true;
        #keep-derivations = true;

        auto-optimise-store = true;

        trusted-users = [ "root" "@wheel" ];
        fallback = true;
        connect-timeout = 5;
        log-lines = 30;
        warn-dirty = false;
      };
    })

    (lib.mkIf cfg.brightnessctl.enable
    { environment.systemPackages = [ pkgs.brightnessctl ];
    })

    (lib.mkIf cfg.tmux.enable
    { environment.systemPackages = [ pkgs.tmux ];
    })

  ];
}
