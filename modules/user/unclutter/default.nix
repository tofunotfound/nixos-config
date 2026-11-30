{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.unclutter;
in

{
  options.userSettings.unclutter.enable = lib.mkEnableOption "enable unclutter";

  config = lib.mkIf cfg.enable
  {
    services.unclutter =
    {
      enable = true;
      package = pkgs.unclutter-xfixes;
      timeout = 1;
      extraOptions =
      [
        "root"
        "jitter 8"
      ];
    };
  };
}
