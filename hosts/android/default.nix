{ config, pkgs, inputs, ... }:

{
  user.shell = "${pkgs.fish}/bin/fish";

  imports =
  [
    ./configuration.nix
  ];

  home-manager.extraSpecialArgs = { inherit inputs; osConfig = config; };
  home-manager =
  {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    config = { config, pkgs, ... }:

    {
      stateVersion = "26.05";
      imports =
      [
        ./home.nix
        ../../modules/user
      ];
    };
  };
}
