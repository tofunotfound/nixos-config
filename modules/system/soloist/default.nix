{ config, lib, ... }:

let
  cfg = config.systemSettings.soloist;
in

{
  options.systemSettings.soloist = {
    enable = lib.mkEnableOption "enable Spotify Soloist";

    name = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
    };

    address = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:33333";
    };
  };

  config = lib.mkIf cfg.enable {
    services.soloist = {
      enable = true;
      apiKeyFile = "/tmp/soloist-api-key";

      initialVolume = 100;

      deviceName = cfg.name;
      websocketAddress = cfg.address;
    };
  };
}
