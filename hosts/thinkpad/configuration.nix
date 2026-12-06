{ ... }:

{
  networking.hostName = "laptop";

  system.stateVersion = "26.05";

  time.timeZone = "Europe/Minsk";
  i18n.defaultLocale = "ru_RU.UTF-8";

  systemSettings =
  {
    default.enable = true;

    # hardware
    bluetooth.enable = true;
    pipewire.enable = true;
    fstrim.enable = true;
    zram.enable = true;
    brightnessctl.enable = true;
    networking.enable = true;

    # software
    boot = "systemd"; # "systemd" or "wsl"
    ly.enable = true;
    tlp.enable = true;
    tmux.enable = true;
    torrent.enable = true;
    steam.enable = true;

    # display server
    xserver.dpi = 96;

    # wm
    wm = "i3";

    # theme
    stylix.enable = true;
  };
}
