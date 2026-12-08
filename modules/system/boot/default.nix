{ config, lib, pkgs, ... }:

let
  cfg = config.systemSettings.boot;
in

{
  options.systemSettings.boot = lib.mkOption
  {
    type = lib.types.enum [ "systemd" ];
    default = "systemd";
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
  ];
}
