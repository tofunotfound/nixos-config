{ config, lib, ... }:

let
  cfg = config.userSettings.dunst;
in

{
  options.userSettings.dunst.enable = lib.mkEnableOption "enable dunst";

  config = lib.mkIf cfg.enable
  {
    services.dunst =
    {
      enable = true;

      settings =
      {
        global =
        {
          origin = "top-right";
          offset = "10x10";
          width = 300;
          height = 100;
          frame_width = 1;
          padding = 10;
          horizontal_padding = 10;
        };
      };
    };

    xdg.configFile."dunst/scripts/battery" =
    {
      executable = true;
      source = ./scripts/battery.sh;
    };

    xdg.configFile."dunst/scripts/brightness" =
    {
      executable = true;
      source = ./scripts/brightness.sh;
    };

    xdg.configFile."dunst/scripts/volume" =
    {
      executable = true;
      source = ./scripts/volume.sh;
    };

    xdg.configFile."dunst/scripts/volume-live" =
    {
      executable = true;
      source = ./scripts/volume-live.sh;
    };
  };
}
