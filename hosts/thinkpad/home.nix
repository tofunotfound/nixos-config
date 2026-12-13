{ ... }:

{
  config =
  {
    userSettings =
    {
      # user
      nickname = "tofunotfound";
      email = "tofunotfound@gmail.com";

      # setup
      st.enable = true;
      kitty.enable = true;
      shell =
      {
        enable = true;
        apps.enable = true;
        extraApps.enable = true;
      };
      xdg.enable = true;

      # programs
      browser = "firefox";

      emacs.enable = true;
      nvim.enable = true;

      git.enable = true;

      syncthing.enable = true;

      mpv.enable = true;

      discord.enable = true;

      opencode.enable = true;

      # theme
      stylix.enable = true;
    };
  };
}
