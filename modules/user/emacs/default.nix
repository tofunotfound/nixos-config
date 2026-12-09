{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.emacs;
in

{
  options.userSettings.emacs.enable = lib.mkEnableOption "enable emacs";

  config = lib.mkIf cfg.enable
  {
    programs.emacs =
    {
      enable = true;
      package = pkgs.emacs-nox;
    };

    services.emacs =
    {
      enable = true;
      defaultEditor = true;
    };
  };
}
