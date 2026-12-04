{ ... }:

{
  userSettings =
  {
    shell =
    {
      enable = true;
      apps.enable = true;
      extraApps.enable = true;
    };

    # programs
    nvim.enable = true;
    telegram = "cli"; # "cli" or "desktop"
    opencode.enable = true;
  };
}
