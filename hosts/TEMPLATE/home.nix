{ ... }:

{
  config =
  {
    userSettings =
    {
      # user
      nickname = "nixos";
      email = "nixos@email.com";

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
      telegram = "cli"; # "cli" or "desktop"

      opencode.enable = true;

      # theme
      sthylix.enable = true;

      # wm
      rofi.dpi = 196;
    };
  };
}
