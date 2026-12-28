{
  config,
  osConfig,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.userSettings;
in

{
  options.userSettings = {
    warpd.enable = lib.mkEnableOption "enable warpd";
    mpv.enable = lib.mkEnableOption "enable mpv";

    discord.enable = lib.mkEnableOption "enable discord";
    opencode.enable = lib.mkEnableOption "enable opencode";
  };

  config = {
    home.packages = lib.filter lib.isDerivation (
      with pkgs;
      [
        (if cfg.warpd.enable then warpd else null)
        (if cfg.mpv.enable then mpv else null)
        (if cfg.discord.enable then vesktop else null)
        (if cfg.opencode.enable then opencode else null)
        (if (osConfig.systemSettings.i3.enable) then playerctl else null)
        (if (osConfig.systemSettings.i3.enable) then maim else null)
      ]
    );
  };
}
