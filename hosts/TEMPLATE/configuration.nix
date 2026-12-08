{ ... }:

{
  config =
  {
    systemSettings =
    {
      # user
      user = "nixos";
      hostname = "nixos";

      # hardware
      networkmanager.enable = true;
      bluetooth.enable = true;
      pipewire.enable = true;
      fstrim.enable = true;
      zram.enable = true;
      brightnessctl.enable = true;

      # software
      ly.enable = true;
      tmux.enable = true;
      torrent.enable = true;
      steam.enable = true;

      # display server
      xserver.dpi = 96;

      # wm
      i3.enable = true;

      # theme
      stylix =
      {
        enable = true;

        fonts =
        {
          default = 15;
          term = 20;
        };
      };
    };
  };
}
