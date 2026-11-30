{ config, lib, ... }:

let
  cfg = config.userSettings.i3blocks;
in

{

  xdg.configFile = lib.mkIf cfg.enable
  {
    "i3blocks/blocklets/battery" =
    {
      executable = true;
      source = ./battery.sh;
    };

    "i3blocks/blocklets/cpu_stat" =
    {
      executable = true;
      source = ./cpu_stat.sh;
    };

    "i3blocks/blocklets/disk" =
    {
      executable = true;
      source = ./disk.sh;
    };

    "i3blocks/blocklets/memory" =
    {
      executable = true;
      source = ./memory.sh;
    };

    "i3blocks/blocklets/time" =
    {
      executable = true;
      source = ./time.sh;
    };

    "i3blocks/blocklets/volume" =
    {
      executable = true;
      source = ./volume.sh;
    };

    "i3blocks/blocklets/wifi" =
    {
      executable = true;
      source = ./wifi.sh;
    };
  };

}
