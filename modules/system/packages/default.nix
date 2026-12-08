{ config, lib, pkgs, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.brightnessctl.enable = lib.mkEnableOption "enable brightnessctl";
  options.systemSettings.tmux.enable = lib.mkEnableOption "enable tmux";

  config = lib.mkMerge
  [
    (lib.mkIf cfg.brightnessctl.enable
    {
      environment.systemPackages = [ pkgs.brightnessctl ];
    })

    (lib.mkIf cfg.tmux.enable
    {
      environment.systemPackages = [ pkgs.tmux ];
    })

  ];
}
