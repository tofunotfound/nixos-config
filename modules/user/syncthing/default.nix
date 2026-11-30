{ config, lib, ... }:

let
  cfg = config.userSettings.syncthing;
in

{
  options.userSettings.syncthing.enable = lib.mkEnableOption "enable syncthing";

  config = lib.mkIf cfg.enable
  {
    services.syncthing.enable = true;
  };
}
