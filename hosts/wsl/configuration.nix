{ ... }:

{
  networking.hostName = "wsl";

  system.stateVersion = "26.05";

  time.timeZone = "Europe/Minsk";
  i18n.defaultLocale = "ru_RU.UTF-8";

  systemSettings =
  {
    default.enable = true;

    # software
    boot = "wsl"; # "systemd" or "wsl"
  };
}
