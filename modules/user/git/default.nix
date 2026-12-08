{ config, lib, ... }:

let
  cfg = config.userSettings;
in

{
  options.userSettings =
  {
     git.enable = lib.mkEnableOption "enable git settings";

     email = lib.mkOption
     {
       type = lib.types.str;
     };

     nickname = lib.mkOption
     {
       type = lib.types.str;
     };
  };

  config = lib.mkIf cfg.git.enable
  {
    programs.git =
    {
      enable = true;

      settings =
      {
        user =
        {
          name = cfg.nickname;
          email = cfg.email;
        };
        init.defaultBranch = "main";
      };
    };
  };
}
