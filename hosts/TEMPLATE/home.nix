{ ... }:

{
  config =
  {
    userSettings =
    {
      # user
      nickname = "nixos";
      email = "nixos@email.com";

      # terminal
      terminal = "kitty"; # "kitty" or "alacritty"
      shell =
      {
        enable = true;
        apps.enable = true;
        extraApps.enable = true;
      };

      # programs
      git.enable = true;
      nvim.enable = true;
      xdg.enable = true;

      browser = "firefox";

      syncthing.enable = true;

      mpv.enable = true;

      discord.enable = true;
      telegram = "cli"; # "cli" or "desktop"

      opencode.enable = true;

      # wm
      rofi.dpi = 196;
    };
  };
}
