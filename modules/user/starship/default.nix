{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.userSettings.starship;
in

{
  options.userSettings.starship.enable = lib.mkEnableOption "enable starship promt";

  config = lib.mkIf cfg.enable {
    programs.starship = {
      enable = true;
      enableFishIntegration = true;

      settings = {
        add_newline = false;

        format = "$os$directory$git_branch$git_status$fill$cmd_duration$line_break$character";

        os = {
          disabled = false;
          format = "[$symbol](fg:blue)";
          symbols = {
            NixOS = " ";
          };
        };

        directory = {
          truncation_length = 0;
          truncate_to_repo = false;
          read_only = "  ";
        };

        cmd_duration = {
          disabled = false;
          min_time = 0;
          show_milliseconds = true;
          format = "$duration";
        };

        character = {
          success_symbol = "[\\$](bold green)";
          error_symbol = "[\\$](bold red)";
        };
      };
    };
  };
}
