{ ... }:

{
  config =
  {
    userSettings =
    {
      # user
      nickname = "tofunotfound";
      email = "tofunotfound@gmail.com";

      # terminal
      terminal = "kitty"; # "kitty" or "alacritty"
      shell =
      {
        enable = true;
        apps.enable = true;
        extraApps.enable = true;
      };

      # programs
      xdg.enable = true;
      git.enable = true;
      browser = "firefox";
      nvim.enable = true;
      syncthing.enable = true;
      warpd.enable = true;
      mpv.enable = true;
      discord.enable = true;
      telegram = "cli"; # "cli" or "desktop"
      opencode.enable = true;

      # wm
      rofi.dpi = 196;
    };
  };
}
