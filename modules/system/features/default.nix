{ config, lib, ... }:

let
  cfg = config.systemSettings;
in

{
  options.systemSettings =
  {
    fstrim.enable = lib.mkEnableOption "enable fstrim";
    zram.enable = lib.mkEnableOption "enable zram";
    steam.enable = lib.mkEnableOption "enable steam";
  };

  config =
  {
    services.fstrim.enable = cfg.fstrim.enable;
    zramSwap.enable = cfg.zram.enable;
    programs.steam.enable = cfg.steam.enable;
  };
}
