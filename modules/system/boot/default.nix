{ config, lib, pkgs, ... }:

let
  cfg = config.systemSettings.boot;
in

{
  options.systemSettings.boot = {
    enable = lib.mkEnableOption "enable boot loader";
  };
  
  config = lib.mkIf cfg.enable {
    boot = {
      loader.systemd-boot.enable = true;
      loader.efi.canTouchEfiVariables = true;
      kernelPackages = pkgs.linuxPackages_latest;
    };
  };
}
