{ osConfig, lib, ... }:

{
  stylix = lib.mkIf osConfig.systemSettings.stylix.enable
  {
    targets.firefox =
    {
      profileNames = [ "default" ];
      colorTheme.enable = true;
    };

    targets =
    {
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
}
