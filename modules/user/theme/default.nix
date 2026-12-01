{ osConfig, lib, ... }:

{
  config= lib.optionalAttrs osConfig.systemSettings.stylix.enable
  {
    stylix =
    {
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
      };
    };
  };
}
