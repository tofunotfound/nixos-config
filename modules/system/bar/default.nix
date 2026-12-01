{ config, lib, ... }:

let
  cfg = config.systemSettings.bar;
in

{
  options.systemSettings.bar = lib.mkOption
  {
    type = lib.types.enum [ "polybar" ];
    default = "polybar";
  };

  config = lib.mkMerge
  [
    (lib.mkIf (cfg == "polybar")
    {
      home-manager.users.tofu.userSettings =
      {
        polybar.enable = lib.mkDefault true;
      };
    })
  ];
}
