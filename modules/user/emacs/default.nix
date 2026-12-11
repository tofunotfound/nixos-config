{ config, lib, pkgs, ... }:

let
  cfg = config.userSettings.emacs;
in

{
  options.userSettings.emacs.enable = lib.mkEnableOption "enable emacs";

  config = lib.mkIf cfg.enable
  {
    programs.emacs =
    {
      enable = true;
      package = pkgs.emacs-nox;

      extraConfig =
      ''
        (setq system-time-locale "C")
        (global-visual-line-mode 1)

        (setq display-line-numbers-type 'visual)
	(global-display-line-numbers-mode 1)

        (with-eval-after-load 'org
          (add-to-list 'org-modules 'org-habit)
          (require 'org-habit)
          (setq org-log-into-drawer t))

        (with-eval-after-load 'org-habit
          (setq org-habit-show-habits-only-for-today nil))

        (setq org-agenda-prefix-format
          '((agenda . "%?-12t% s")
           (todo   . "")
           (tags   . "")
           (search . "")))
        (setq org-agenda-use-time-grid nil)

        (require 'org-id)
        (setq org-id-link-to-org-use-id 'use-existing)

      '';
    };

    services.emacs =
    {
      enable = true;
      defaultEditor = true;
    };
  };
}
