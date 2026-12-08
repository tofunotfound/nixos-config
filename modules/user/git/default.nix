{ config, lib, ... }:

let
  cfg = config.userSettings;
in

{
  options.userSettings =
  {  email = lib.mkOption
     {
       type = lib.types.str;
     };

     nickname = lib.mkOption
     {
       type = lib.types.str;
     };
  };

  config =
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
