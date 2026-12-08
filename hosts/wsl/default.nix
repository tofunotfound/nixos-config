{ config, lib, inputs, ... }:

let
  cfg = config.systemSettings.user;
in

{
  imports =
  [
    ./configuration.nix
    ./hardware-configuration.nix
    ../../modules/system
  ];

  config =
  {
    home-manager =
    {
      extraSpecialArgs = { inherit inputs; };

      users.${cfg} =
      {
        imports =
        [
          ./home.nix
          ../../modules/user
        ];
      };
    };
  };
}
