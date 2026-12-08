{
  outputs =
  {
    self,
    nixpkgs,
    nixpkgs-stable,
    nixos-hardware,
    home-manager,
    nixos-wsl,
    stylix,
    tele-client,
    ...
  }@inputs:

    let
      commonModules =
      [
        { _module.args = { inherit inputs; }; }

        home-manager.nixosModules.home-manager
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
            nixos-hardware.nixosModules.lenovo-thinkpad-t480
          ];
        };


        wsl = nixpkgs.lib.nixosSystem
        {
          system = "x86_64-linux";
          modules = commonModules ++
          [
            ./hosts/wsl
            nixos-wsl.nixosModules.default
          ];
        };
      };
    };

  inputs =
  {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    home-manager.url = "github:nix-community/home-manager/master"; 
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";

    stylix.url = "github:danth/stylix";
    stylix.inputs.nixpkgs.follows = "nixpkgs";

    tele-client.url = "github:sorokin-vladimir/tele";
    tele-client.inputs.nixpkgs.follows = "nixpkgs";
  };
}

