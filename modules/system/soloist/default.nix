{ config, lib, pkgs, ... }:

let
  cfg = config.systemSettings.soloist;
in

{
  options.systemSettings.soloist.enable = lib.mkEnableOption "enable Spotify Soloist";

  config = lib.mkIf cfg.enable
  {
    services.soloist =
    {
      enable = true;
      apiKeyFile = "/tmp/soloist-api-key";
      
      initialVolume = 100;
      
      deviceName = config.networking.hostName;
      websocketAddress = "127.0.0.1:35755";
    };
  };
}
