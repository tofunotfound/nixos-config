{ config, lib, ... }:

let
  cfg = config.systemSettings.bluetooth;
in

{
  options.systemSettings.bluetooth.enable = lib.mkEnableOption "enable bluetooth";

  config = lib.mkIf cfg.enable
  {
    hardware.bluetooth =
    {
      enable = true;
    };
  };
}
