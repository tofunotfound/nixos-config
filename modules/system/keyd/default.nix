{
  config,
  lib,
  ...
}:

let
  cfg = config.systemSettings.keyd;
in

{
  options.systemSettings.keyd.enable = lib.mkEnableOption "enable kyed";

  config = {
    services.keyd = {
      enable = true;

      keyboards.default = {
        ids = [ "*" ];
        settings = {
          main = {
            capslock = "overload(nav, esc)";
            sysrq = "rightmeta";
          };

          nav = {
            w = "up";
            a = "left";
            s = "down";
            d = "right";
            q = "home";
            e = "end";
            r = "pageup";
            f = "pagedown";
          };
        };
      };
    };
  };
}
