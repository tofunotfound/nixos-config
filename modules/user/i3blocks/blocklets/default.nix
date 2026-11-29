{ ... }:

{

  xdg.configFile."i3blocks/blocklets/battery" =
  { executable = true;

    source = ./battery.sh;
  };

  xdg.configFile."i3blocks/blocklets/cpu_stat" =
  { executable = true;

    source = ./cpu_stat.sh;
  };

  xdg.configFile."i3blocks/blocklets/disk" =
  { executable = true;

    source = ./disk.sh;
  };

  xdg.configFile."i3blocks/blocklets/memory" =
  { executable = true;

    source = ./memory.sh;
  };

  xdg.configFile."i3blocks/blocklets/time" =
  { executable = true;

    source = ./time.sh;
  };

  xdg.configFile."i3blocks/blocklets/volume" =
  { executable = true;

    source = ./volume.sh;
  };

  xdg.configFile."i3blocks/blocklets/wifi" =
  { executable = true;

    source = ./wifi.sh;
  };

}
