{ ... }:

{
  networking.hostName = "wsl";

  system.stateVersion = "26.05";

  time.timeZone = "Europe/Minsk";
  i18n.defaultLocale = "ru_RU.UTF-8";

  wsl =
  {
    enable = true;
    defaultUser = "nixos";
  };

  systemSettings =
  {
    default.enable = true;
  };
}
