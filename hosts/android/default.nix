{ config, pkgs, inputs, ... }:

{
  user.shell = "${pkgs.fish}/bin/fish";

  imports =
  [
    ./configuration.nix
  ];

  home-manager.extraSpecialArgs = { inherit inputs; };
  home-manager =
  {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    config =
    {
      stateVersion = "26.05";
      imports = { config, pkgs, ... }:
      [
        ./home.nix
        ../../modules/user
      ];
    };
  };
}
