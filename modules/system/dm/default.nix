{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings.ly;
in

{
  options.systemSettings.ly.enable = lib.mkEnableOption "enable ly";

  config = lib.mkIf cfg.enable {
    services.displayManager.ly = {
      enable = true;

      settings = {
        clear_password = true;
        default_input = "password";
        save = true;
        vi_mode = true;
        vi_default_mode = "insert";
        clock = "%H:%M";
      };
    };
  };
}
