{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.brightnessctl.enable = lib.mkEnableOption "enable brightnessctl";

  config = lib.mkMerge [
    (lib.mkIf cfg.brightnessctl.enable {
      environment.systemPackages = [ pkgs.brightnessctl ];
    })
  ];
}
