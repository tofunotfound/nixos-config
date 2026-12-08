{ ... }:

{
  config =
  {
    userSettings =
    {
      # user
      nickname = "tofunotfound";
      email = "tofunotfound@gmail.com";

      # terminal
      shell =
      {
        enable = true;
        apps.enable = true;
        extraApps.enable = true;
      };

      # programs
      git.enable = true;
      nvim.enable = true;
      telegram = "null"; # "cli" or "desktop"
      opencode.enable = false;
    };
  };
}
