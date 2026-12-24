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
      package = pkgs.emacs;
      extraPackages = epkgs: with epkgs;
      [
        nix-mode

        telega
        
        vterm

        vertico
        orderless
        indent-bars
      ];

      extraConfig =
      ''
        (setq system-time-locale "C")
        (global-visual-line-mode 1)
        (global-font-lock-mode 1)
      	(menu-bar-mode -1)
        (tool-bar-mode -1)
        (scroll-bar-mode -1)
        (tooltip-mode -1)

        (use-package indent-bars
          :hook (prog-mode . indent-bars-mode))

        (use-package vertico
          :init
          (vertico-mode 1))

        (use-package orderless
          :custom
          (completion-styles '(orderless basic))
          (completion-category-overrides '((file (styles basic partial-completion)))))

        (setq inhibit-startup-screen t
              redisplay-dont-pause t
              fast-but-imprecise-scrolling t
              gc-cons-threshold (* 50 1000 1000))

        (set-face-attribute 'default nil :height 140)
        (load-theme 'modus-vivendi t)

        (setq display-line-numbers-type 'visual)
      	(global-display-line-numbers-mode 1)

        (with-eval-after-load 'icomplete
          (define-key icomplete-minibuffer-map (kbd "TAB") 'icomplete-force-complete))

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

        (require 'telega)
        (telega-notifications-mode 1)
        (setq telega-use-images t)
      '';
    };

    services.emacs =
    {
      enable = true;
      defaultEditor = true;
      startWithUserSession = "graphical";
      client.enable = true;
    };
  };
}
