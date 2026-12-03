{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.shell;
in

{
  options.userSettings.shell.enable = lib.mkEnableOption "enable fish";
  options.userSettings.shell.apps.enable = lib.mkEnableOption "enable shell apps";
  options.userSettings.shell.extraApps.enable = lib.mkEnableOption "enable shell extra apps";

  config = lib.mkMerge
  [
    (lib.mkIf cfg.enable
    {
      programs.fish =
      {
        enable = true;
        interactiveShellInit = "set fish_greeting";
      };
    })

    (lib.mkIf cfg.apps.enable
    {
      home.packages = with pkgs;
      [
        wget
      ];

      userSettings =
      {
        starship.enable = true;
      };
    })

    (lib.mkIf cfg.extraApps.enable
    {
      home.packages = with pkgs;
      [
        btop
        yazi
        feh
      ];

      userSettings =
      {
        fastfetch.enable = true;
      };
    })
  ];
}
