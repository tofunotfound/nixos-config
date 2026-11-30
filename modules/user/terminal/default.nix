{ config, lib, ... }:

let
  cfg = config.userSettings.terminal;
in

{
  options.userSettings.terminal = lib.mkOption
  {
    type = lib.types.enum [ "null" "alacritty" "kitty" ];
    default = "null";
  };

  config = lib.mkMerge
  [
    (lib.mkIf (cfg == "alacritty")
    {
      programs.alacritty =
      {
        enable = true;
      };
    })

    (lib.mkIf (cfg == "kitty")
    {
      programs.kitty =
      {
        enable = true;

        settings =
        {
          confirm_os_window_close = 0;

          #modify_font = "cell_height -3px";
        };
      };
    })
  ];
}
