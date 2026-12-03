{ config, lib, ... }:

let
  cfg = config.systemSettings.networking;
in

{
  options.systemSettings.networking.enable = lib.mkEnableOption "enable networking settings";

  config = lib.mkIf cfg.enable
  {
    networking =
    {
      networkmanager.enable = true;

      firewall =
      {
      };
    };
  };
}
