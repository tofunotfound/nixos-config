{ config, lib, ... }:

let
  cfg = config.systemSettings.user;
in

{
  options.systemSettings.user = lib.mkOption {
    type = lib.types.str;
  };

  config = {
    users.users.${cfg} = {
      isNormalUser = true;
      extraGroups = [
        "networkmanager"
        "wheel"
        "pipewire"
      ];
    };

    home-manager.users.${cfg} = {
      home.username = cfg;
      home.homeDirectory = "/home/" + cfg;
      home.backupFileExtension = "backup";
    };
  };
}
