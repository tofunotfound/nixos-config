{ config, pkgs, inputs, ... }:

{
  user.shell = "${pkgs.fish}/bin/fish";

  imports =
  [
    ./configuration.nix
  ];

  home-manager =
  {
    #useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";

    config =
    {
      _module.args = { inherit inputs; };

      home.stateVersion = "24.05";

      imports =
      [
        ./home.nix
        ../../modules/user
      ];

      disabledModules =
      [
        ../../modules/user/theme
        ../../modules/user/packages
      ];
    };
  };
}
