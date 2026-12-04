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
  };

  system.stateVersion = "24.05";
}
