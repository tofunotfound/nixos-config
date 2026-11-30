{ config, lib, ... }:

let
  cfg = config.systemSettings.bar;
in

{
  options.systemSettings.bar = lib.mkOption
  {
    type = lib.types.enum [ "i3blocks" "polybar" ];
    default = "i3blocks";
  };

  config = lib.mkMerge
  [
    (lib.mkIf (cfg == "i3blocks")
    {
      home-manager.users.tofu.userSettings =
      {
        i3blocks.enable = lib.mkDefault true;
      };
    })
  ];
}
