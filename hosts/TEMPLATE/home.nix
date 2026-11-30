{ ... }:

{
  userSettings =
  {
    terminal = "kitty"; # "kitty" or "alacritty"
    shell =
    {
      enable = true;
      apps.enable = true;
      extraApps.enable = true;
    };

    # programs
    browser = "firefox";
    nvim.enable = true;
    syncthing.enable = true;
    warpd.enable = true;
    mpv.enable = true;
    discord.enable = true;
    telegram = "cli"; # "cli" or "desktop" or "null"
    opencode.enable = true;

    # wm
    rofi.dpi = 196;
  };
}
