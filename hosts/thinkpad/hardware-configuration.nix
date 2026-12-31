{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "nvme"
    "usb_storage"
    "sd_mod"
  ];
  #boot.kernelModules = [ "kvm-intel" ];

  fileSystems."/" = {
    label = "NIXROOT";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    label = "NIXBOOT";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  services.upower.enable = true;
  systemSettings.boot.enable = true;
}
