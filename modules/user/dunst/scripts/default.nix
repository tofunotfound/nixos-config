{ ... }:

{

  xdg.configFile."dunst/scripts/battery" =
  { executable = true;

    source = ./battery.sh;
  };

  xdg.configFile."dunst/scripts/brightness" =
  { executable = true;

    source = ./brightness.sh;
  };

  xdg.configFile."dunst/scripts/volume" =
  { executable = true;

    source = ./volume.sh;
  };

  xdg.configFile."dunst/scripts/volume-live" =
  { executable = true;

    source = ./volume-live.sh;
  };

}
