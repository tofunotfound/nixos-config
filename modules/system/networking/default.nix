{ config, lib, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings = {
    hostname = lib.mkOption {
      type = lib.types.str;
    };

    networkmanager.enable = lib.mkEnableOption "enable networking manager";
    firewall.enable = lib.mkEnableOption "enable firewall settings";
  };
  
  config = {
    networking = {
      hostName = cfg.hostname;

      networkmanager = lib.mkIf cfg.networkmanager.enable {
        enable = true;
      };

      firewall = lib.mkIf cfg.networkmanager.enable {
        allowedTCPPorts = [
        ];
        allowedUDPPorts = [
        ];
      };
    };
  };
}
