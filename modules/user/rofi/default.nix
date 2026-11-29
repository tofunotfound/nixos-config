{ config, lib, pkgs, ... }:

let
  cfg = config.myHomeModules.desktop;
in

{

  options.myHomeModules.desktop.rofi.enable = lib.mkEnableOption "enable rofi";

  options.myHomeModules.desktop.rofi.dpi = lib.mkOption
  { type = lib.types.int;
    default = 200;
  };

  imports = [ ./scripts ];

  config = lib.mkIf cfg.rofi.enable {
    home.packages = with pkgs;
      [ util-linux ];

    programs.rofi =
    { enable = true;

      settings =
      { dpi = cfg.rofi.dpi;

        matching = "fuzzy";
        sort = true;
        sorting-method = "fzf";
      };
    };

  };

}
