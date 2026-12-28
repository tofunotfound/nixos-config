{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings.ly;
in

{
  options.systemSettings.ly.enable = lib.mkEnableOption "enable ly";

  config = lib.mkIf cfg.enable {
    services.displayManager.ly.enable = true;
  };
}
