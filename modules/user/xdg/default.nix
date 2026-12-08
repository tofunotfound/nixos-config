{ config, lib, ... }:

let
  cfg = config.userSettings.xdg;
in

{
  options.userSettings.xdg.enable = lib.mkEnableOption "enable xdg user dirs";

  config = lib.mkIf cfg.enable
  {
    xdg.enable = true;

    xdg.userDirs =
    {
      enable = true;
      createDirectories = true;

      music = "${config.home.homeDirectory}/media/music";
      videos = "${config.home.homeDirectory}/media/videos";
      pictures = "${config.home.homeDirectory}/media/pictures";
      download = "${config.home.homeDirectory}/downloads";
      documents = "${config.home.homeDirectory}/documents";
      publicShare = "${config.home.homeDirectory}/sync";
      desktop = null;
      templates = null;
      projects = null;

      extraConfig =
      {
        XDG_SCREENSHOT_DIR = "${config.home.homeDirectory}/media/screenshots";
        XDG_NOTES_DIR = "${config.home.homeDirectory}/notes";
      };
    };

    xdg.mime.enable = true;
    xdg.mimeApps.enable = true;
  };
}
