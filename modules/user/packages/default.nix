{ config, osConfig, lib, pkgs, inputs, ... }:

let
  cfg = config.userSettings;
in

{
  options.userSettings =
  {
    warpd.enable = lib.mkEnableOption "enable warpd";
    mpv.enable = lib.mkEnableOption "enable mpv";

    discord.enable = lib.mkEnableOption "enable discord";
    opencode.enable = lib.mkEnableOption "enable opencode";

    telegram = lib.mkOption
    {
      type = lib.types.enum [ "null" "cli" "desktop" ];
      default = "null";
    };
  };

  config =
  {
    home.packages = lib.filter lib.isDerivation (with pkgs;
    [
      (if cfg.warpd.enable then warpd else null)
      (if cfg.mpv.enable then mpv else null)
      (if cfg.discord.enable then discord else null)
      (if cfg.opencode.enable then opencode else null)

      (if (cfg.telegram == "cli") then inputs.tele-client.packages.${pkgs.system}.default else null)
      (if (cfg.telegram == "desktop") then telegram-desktop else null)

      (if (osConfig.systemSettings.wm == "i3") then playerctl else null)
      (if (osConfig.systemSettings.wm == "i3") then maim else null)
    ]);
  };
}
