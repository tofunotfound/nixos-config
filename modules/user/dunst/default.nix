{ config, lib, ... }:

let
  cfg = config.myHomeModules.desktop.dunst;
in

{

  imports =
  [ ./scripts/battery
    ./scripts/brightness
    ./scripts/volume
    ./scripts/watch
  ];

  options.myHomeModules.desktop.dunst.enable = lib.mkEnableOption "enable dunst";

  config = lib.mkIf cfg.enable
  { services.dunst =
    { enable = true;

      settings =
      { global =
        { origin = "bottom-right";
          offset = "10x30";
          width = 300;
          height = 100;
          frame_width = 1;
          padding = 10;
          horizontal_padding = 10;
        };
      };
    };

    systemd.user.services.low-battery =
    { Unit =
      { Description = "Low battery notification";
      };
      Service =
      { Type = "oneshot";
        ExecStart = "${config.xdg.configHome}/dunst/scripts/battery";
      };
    };

    systemd.user.timers.low-battery =
    { Unit =
      { Description = "Check battery level";
      };
      Timer =
      { OnBootSec = "1min";
        OnUnitActiveSec = "1min";
        AccuracySec = "1s";
      };
      Install =
      { WantedBy = [ "timers.target" ];
      };
    };
  };

}
