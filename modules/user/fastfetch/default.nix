{ config, lib, ... }:

let
  cfg = config.userSettings.fastfetch;
in

{
  options.userSettings.fastfetch.enable = lib.mkEnableOption "enable fastfetch";

  config = lib.mkIf cfg.enable
  {
    programs.fastfetch =
    {
      enable = true;

      settings =
      {
        logo =
        {
          source = "NixOS2";
          padding =
          {
            left = 2;
            right = 2;
          };
        };

        display.disableLinewrap = true;

        modules =
        [
          "os"
          {
            type = "command";
            key = "Gen";
            text = ''echo "$(readlink /nix/var/nix/profiles/system | grep -oE '[0-9]+') ($(stat -c %y /nix/var/nix/profiles/system | cut -d' ' -f1))"'';
          }
          {
            type = "host";
            format = "{family}";
          }
          "kernel"
          "uptime"
          {
            type = "disk";
            folders = "/";
            key = "Age";
            format = "{days} days, {hours} hours";
          }
          "processes"
          "packages"
          {
            type = "wm";
            key = "WM";
          }
          "break"
          {
            type = "cpu";
            format = "{name}";
          }
          {
            type = "gpu";
            format = "{name}";
          }
          {
            type = "display";
            key = "Display";
            format = "{width}x{height} in {inch}\", {refresh-rate} Hz";
          }
          "memory"
          "disk"
          "break"
          {
            type = "battery";
            key = "Bat{index}";
          }
        ];
      };
    };
  };
}
