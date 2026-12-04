{
  outputs = { self, nixpkgs, nixpkgs-stable, home-manager, nixos-wsl, nix-on-droid, stylix, tele-client, ... }@inputs:

    let
      commonModules =
      [
        { _module.args = { inherit inputs; }; }

        home-manager.nixosModules.home-manager
        nixos-wsl.nixosModules.default
        stylix.nixosModules.stylix
      ];
    in

    {
      nixosConfigurations =
      {
        thinkpad = nixpkgs.lib.nixosSystem
        {
          system = "x86_64-linux";
          modules = commonModules ++
          [
            ./hosts/thinkpad
          ];
        };


        wsl = nixpkgs.lib.nixosSystem
        {
          system = "x86_64-linux";
          modules = commonModules ++
          [
            ./hosts/wsl
          ];
        };
      };

      nixOnDroidConfigurations =
      {
        android = nix-on-droid.lib.nixOnDroidConfiguration
        {
          pkgs = import nixpkgs { system = "aarch64-linux"; };
          extraSpecialArgs = { inherit inputs; };
          modules =
          [
            ./hosts/android
          ];
        };
      };
    };

  inputs =
  {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";

    home-manager.url = "github:nix-community/home-manager/master"; 
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";

    nix-on-droid.url = "github:nix-community/nix-on-droid";
    nix-on-droid.inputs.nixpkgs.follows = "nixpkgs";
    nix-on-droid.inputs.home-manager.follows = "home-manager";

    tele-client.url = "github:sorokin-vladimir/tele";
    tele-client.inputs.nixpkgs.follows = "nixpkgs";

    stylix.url = "github:danth/stylix";
    stylix.inputs.nixpkgs.follows = "nixpkgs";
  };
}

