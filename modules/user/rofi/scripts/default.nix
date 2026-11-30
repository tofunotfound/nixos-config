{ config, lib, ... }:

let
  cfg = config.userSettings.rofi;
in

{

  xdg.configFile = lib.mkIf cfg.enable
  {
    "rofi/scripts/calendar" =
    {
      executable = true;
      source = ./calendar.sh;
    };
  };

}
