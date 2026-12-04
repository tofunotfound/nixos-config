{ pkgs, ... }:

{
  nix.extraOptions = '' experimental-features = nix-command flakes '';

  environment.packages = with pkgs;
  [
    neovim
    p7zip
    btop
    git
    openssh
  ];

  environment.sessionVariables = {
    EDITOR = "nvim";
  };

  system.stateVersion = "26.05";
}
