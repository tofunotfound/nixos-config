{ ... }:

{
  config = {
    systemSettings = {
      # user
      user = "nixos";
      hostname = "nixos";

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
      torrent.enable = true;
      steam.enable = true;
      soloist = {
        enable = true;

        name = "nixos";
        address = "0.0.0.0:0";
      };

      # display server
      xserver.dpi = 96;

      # wm
      i3.enable = true;

      # theme
      stylix = {
        enable = true;

        fonts = {
          default = 15;
          term = 20;
        };
      };
    };
  };
}
