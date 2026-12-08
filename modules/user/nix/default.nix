{ ... }:

{
  config =
  {
    xdg.configFile."nixpkgs/config.nix" =
    {
      text = "{ allowUnfree = true; }";
    };

    home.stateVersion = "26.05";
  };
}
