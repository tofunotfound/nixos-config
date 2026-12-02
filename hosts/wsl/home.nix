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
    nvim.enable = true;
    syncthing.enable = false;
    telegram = "cli"; # "cli" or "desktop" or "null"
    opencode.enable = true;
  };
}
