{ ... }:

{
  config = {
    systemSettings = {
      # user
      user = "tofu";
      hostname = "laptop";

      # hardware
      pipewire.enable = true;
      bluetooth.enable = true;
      fstrim.enable = true;
      zram.enable = true;
      brightnessctl.enable = true;

      # networking
      networkmanager.enable = true;
      firewall = {
        enable = true;
      };

      # software
      ly.enable = true;
      torrent.enable = false;
      soloist = {
        enable = false;
      };

      steam.enable = false;

      # wm
      i3.enable = true;

      # theme
      stylix = {
        enable = true;
      };
    };
  };
}
