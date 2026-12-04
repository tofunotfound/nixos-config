{ config, pkgs, inputs, ... }:

{
  user.shell = "${pkgs.fish}/bin/fish";

  imports =
  [
    ./configuration.nix
  ];

  home-manager =
  {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";

    config =
    {
      _module.args =
      {
        inherit inputs;
        osConfig =
        {
          systemSettings.stylix.enable = false;
        };
      };

      home.stateVersion = "26.05";

      imports =
      [
        ./home.nix
        ../../modules/user
      ];
    };
  };
}
