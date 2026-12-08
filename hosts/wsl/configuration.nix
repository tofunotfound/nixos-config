{ ... }:

{
  config =
  {
    systemSettings =
    {
      # user
      user = "tofu";
      hostname = "wsl";

      # software
      tmux.enable = true;
      torrent.enable = false;

      # theme
      stylix =
      {
        enable = true;
      };
    };
  };
}
