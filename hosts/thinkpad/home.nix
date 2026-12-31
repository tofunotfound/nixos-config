{ ... }:

{
  config = {
    userSettings = {
      # user
      nickname = "tofunotfound";
      email = "tofunotfound@gmail.com";

      # setup
      st.enable = true;
      shell = {
        enable = true;
        apps.enable = true;
        extraApps.enable = true;
      };

      xdg.enable = true;

      # editor
      emacs = {
        enable = true;
        daemon.enable = true;

        telega.enable = true;
      };

      # programs
      browser = "firefox";
      mpv.enable = true;
      git.enable = true;
      syncthing.enable = true;
      discord.enable = false;
      opencode.enable = true;

      # theme
      stylix.enable = true;

      # wm
      rofi.dpi = 196;
    };
  };
}
