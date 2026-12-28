{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings.xserver;
in

{
  options.systemSettings.xserver.enable = lib.mkEnableOption "enable xserver";
  options.systemSettings.xserver.dpi = lib.mkOption {
    type = lib.types.int;
    default = 96;
  };

  config = lib.mkIf cfg.enable {
    services = {
      xserver = {
        enable = true;
        excludePackages = [ pkgs.xterm ];

        dpi = cfg.dpi;

        xkb = {
          layout = "us,ru";
          options = "grp:win_space_toggle,caps:escape,altwin:prtsc_rwin";
        };
      };
    };
  };
}
