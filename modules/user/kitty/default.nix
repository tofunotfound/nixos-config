{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.kitty;
in

{
  options.userSettings.kitty.enable = lib.mkEnableOption "enable kitty";

  config =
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
  };
}
