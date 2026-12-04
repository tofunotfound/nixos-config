{ pkgs, ... }:

{
  nix.extraOptions = '' experimental-features = nix-command flakes '';

  environment.packages = with pkgs;
  [
    p7zip
    btop
    git
    openssh
  ];

  environment.sessionVariables = {
    EDITOR = "nvim";
    XDG_RUNTIME_DIR = "/data/data/com.termux.nix/files/usr/tmp";
  };

  system.stateVersion = "24.05";
}
