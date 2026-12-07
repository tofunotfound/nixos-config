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
    opencode.enable = false;
  };
}
