{ config, lib, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.hostname = lib.mkOption
  {
    type = lib.types.str;
  };
  options.systemSettings.networkmanager.enable = lib.mkEnableOption "enable networking settings";

  config =
  {
    networking =
    {
      hostName = cfg.hostname;

      networkmanager = lib.mkIf cfg.networkmanager.enable
      {
        enable = true;
      };

      firewall =
      {
      };
    };
  };
}
