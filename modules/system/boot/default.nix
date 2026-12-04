{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.systemSettings.boot;
in

{
  options.systemSettings.boot = lib.mkOption
  {
    type = lib.types.enum [ "null" "systemd" "wsl" ];
    default = "null";
  };

  config = lib.mkMerge
  [
    (lib.mkIf (cfg == "systemd")
    {
      boot =
      {
        loader.systemd-boot.enable = true;
        loader.efi.canTouchEfiVariables = true;
        kernelPackages = pkgs.linuxPackages_latest;
      };
    })

    (lib.mkIf (cfg == "wsl")
    {
      wsl.enable = true;
      wsl.defaultUser = "tofu";
      networking.wireless.enable = false;
    })
  ];
}
