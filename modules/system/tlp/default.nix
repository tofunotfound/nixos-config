{ config, lib, ... }:

let
  cfg = config.systemSettings.tlp;
in

{
  options.systemSettings.tlp.enable = lib.mkEnableOption "enable tlp";

  config = lib.mkIf cfg.enable
  {
    services =
    {
      power-profiles-daemon.enable = false;

      tlp =
      {
        enable = true;
      };
    };
  };
}
