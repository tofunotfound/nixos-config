{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.i3.enable = lib.mkEnableOption "enable i3 wm";

  config = lib.mkIf cfg.i3.enable {
    services.xserver.windowManager.i3 = {
      enable = true;
      extraPackages = [ pkgs.xclip ];
    };

    systemSettings = {
      xserver.enable = lib.mkDefault true;
    };

    home-manager.users.${cfg.user} = {
      userSettings = {
        i3.enable = lib.mkDefault true;
        polybar.enable = lib.mkDefault true;
  
        rofi.enable = lib.mkDefault true;
        dunst.enable = lib.mkDefault true;
        unclutter.enable = lib.mkDefault true;
      };

      home.packages = with pkgs; [
        warpd
        playerctl
        maim
      ];
    };
  };
}
