{ pkgs, ... }:

{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  enironment.packages = with pkgs;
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
