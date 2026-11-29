{ osConfig, lib, ... }:

{

  stylix = lib.mkIf osConfig.myModules.desktop.theme.stylix.enable
  { targets.firefox =
    { profileNames = [ "default" ];
      colorTheme.enable = true;
    };

    fonts.sizes.terminal = 11;

    targets =
    { blender.enable = false;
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
