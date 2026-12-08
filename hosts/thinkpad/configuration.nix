{ ... }:

{
  config =
  {
    systemSettings =
    {
      # user
      user = "tofu";
      hostname = "laptop";

      # hardware
      networkmanager.enable = true;
      bluetooth.enable = true;
      pipewire.enable = true;
      fstrim.enable = true;
      zram.enable = true;
      brightnessctl.enable = true;

      # software
      boot = "systemd";
      ly.enable = true;
      tmux.enable = true;
      torrent.enable = true;
      steam.enable = true;

      # display server
      xserver.dpi = 96;

      # wm
      wm = "i3";

      # theme
      stylix =
      {
        enable = true;
      };
    };
  };
}
