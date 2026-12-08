{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.systemSettings.stylix;
in

{
  options.systemSettings =
  {
    stylix.enable = lib.mkEnableOption "enable stylix";
    stylix =
    {
      fonts =
      {
        default = lib.mkOption
        {
          type = lib.types.int;
          default = 15;
        };

        term = lib.mkOption
        {
          type = lib.types.int;
          default = 20;
        };
      };
    };
  };

  config = lib.mkIf cfg.enable
  {
    stylix =
    {
      enable = true;

      base16Scheme =
      {
        base00 = "000000";
        base01 = "181122";
        base02 = "261a34";
        base03 = "4a3a5c";
        base04 = "7a6690";
        base05 = "e6d9f2";
        base06 = "f2e8fa";
        base07 = "fdf6ff";
        base08 = "ff7eb6";
        base09 = "ff9ecd";
        base0A = "f5b8e0";
        base0B = "c4a0ff";
        base0C = "d8b4fe";
        base0D = "a78bfa";
        base0E = "e879f9";
        base0F = "f472b6";
      };

      fonts =
      {
        sizes =
        {
          applications = cfg.fonts.default;
          desktop = cfg.fonts.default;
          popups = cfg.fonts.default;
          terminal = cfg.fonts.default;
        };

        monospace =
        {
          package = pkgs.nerd-fonts.jetbrains-mono;
          name = "JetBrainsMono Nerd Font";
        };
        sansSerif =
        {
          package = pkgs.nerd-fonts.jetbrains-mono;
          name = "JetBrainsMono Nerd Font";
        };
        serif =
        {
          package = pkgs.nerd-fonts.jetbrains-mono;
          name = "JetBrainsMono Nerd Font";
        };
        emoji =
        {
          package = pkgs.noto-fonts-color-emoji;
          name = "Noto Color Emoji";
        };
      };
    };
  };
}
