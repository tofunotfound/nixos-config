{ config, lib, ... }:

let
  cfg = config.systemSettings.pipewire;
in

{
  options.systemSettings.pipewire.enable = lib.mkEnableOption "enable pipewire";

  config = lib.mkIf cfg.enable
  {
    services.pipewire =
    {
      enable = true;
      systemWide = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };

    security.rtkit.enable = true;
  };
}
