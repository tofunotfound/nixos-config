{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.rofi;
in

{
  options.userSettings.rofi.enable = lib.mkEnableOption "enable rofi";
  options.userSettings.rofi.dpi = lib.mkOption
  {
    type = lib.types.int;
    default = 196;
  };

  imports = [ ./scripts ];

  config = lib.mkIf cfg.enable
  {
    home.packages = [ pkgs.util-linux ];

    programs.rofi =
    {
      enable = true;

      settings =
      {
        dpi = cfg.dpi;

        matching = "fuzzy";
        sort = true;
        sorting-method = "fzf";
      };
    };
  };
}
