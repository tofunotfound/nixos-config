{ config, lib, ... }:

let
  cfg = config.userSettings.stylix;
in

{
  options.userSettings.stylix.enable = lib.mkEnableOption "enable stylix for user";

  config= lib.mkIf cfg.enable
  {
    stylix =
    {
      polarity = "dark";

      targets =
      {
        firefox =
        {
          profileNames = [ "default" ];
          colorTheme.enable = true;
        };

        blender.enable = false;
        gnome.enable = false;
        kde.enable = false;
        qt.enable = false;
        vencord.enable = false;
        gedit.enable = false;
        gtksourceview.enable = false;
        forge.enable = false;
        gdu.enable = false;
        sway.enable = false;
        vscode.enable = false;

        emacs.enable = false;
      };
    };
  };
}
