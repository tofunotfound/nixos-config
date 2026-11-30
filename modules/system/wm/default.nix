{ config, osConfig, lib, pkgs, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings.wm = lib.mkOption
  {
    type = lib.types.enum [ "i3" ];
    default = "i3";
  };

  config = lib.mkMerge
  [
    (lib.mkIf (cfg.wm == "i3")
    {
      systemSettings =
      {
        ly.enable = lib.mkDefault true;
        xserver.enable = lib.mkDefault true;
        bar = lib.mkDefault "i3blocks";
      };
      services.xserver.windowManager.i3 =
      {
        enable = true;
        extraPackages = [ pkgs.xclip ];
      };

      home-manager.users.tofu.userSettings =
      {
        dunst.enable = lib.mkDefault true;
        i3.enable = lib.mkDefault true;
        rofi.enable = lib.mkDefault true;
        unclutter.enable = lib.mkDefault true;
      };
    })
  ];
}
