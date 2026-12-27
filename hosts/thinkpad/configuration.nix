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
      ly.enable = true;
      tmux.enable = true;
      torrent.enable = true;
      steam.enable = true;
      soloist.enable = true;

      # wm
      i3.enable = true;

      # theme
      stylix =
      {
        enable = true;
      };
    };
  };
}
