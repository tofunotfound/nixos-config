{ config, lib, ... }:

{

  xdg.configFile = lib.mkIf config.myHomeModules.desktop.rofi.enable
  { "rofi/scripts/calendar" =
    { executable = true;

      source = ./calendar.sh;
    };
  };

}
