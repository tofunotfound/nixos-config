{ config, lib, ... }:

let
  cfg = config.myHomeModules.systemd;
in

{

  options.myHomeModules.systemd.enable = lib.mkEnableOption "custom user services";

  config = lib.mkIf cfg.enable
  { xdg.configFile."systemd/mute-led" =
    { executable = true;

      source = ./mute-led.sh;
    };

    systemd.user.services.mute-led =
    { Unit =
      { Description = "Sync mute LED with audio state";
      };
      Service =
      { Type = "simple";
        ExecStart = "${config.xdg.configHome}/systemd/mute-led";
        Restart = "always";
      };
      Install =
      { WantedBy = [ "default.target" ];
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
