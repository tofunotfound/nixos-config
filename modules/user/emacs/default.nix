{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.userSettings.emacs;
in

{
  options.userSettings.emacs = {
    enable = lib.mkEnableOption "enable emacs";
    daemon.enable = lib.mkEnableOption "enable emacs daemon";

    package = lib.mkOption {
      type = lib.types.str;
      default = "emacs";

    };

    telega.enable = lib.mkEnableOption "enable telega.el";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      programs.emacs = {
        enable = true;
        package = pkgs.${cfg.package};
        extraPackages = epkgs: with epkgs; [
            mood-line
            
            yaml-mode
            toml-mode
            ssh-config-mode
            markdown-mode
            nix-mode
  
            telega
            magit
            vterm
            dashboard
  
            rainbow-delimiters
            vertico
            orderless
            olivetti
  
            dired-preview
            
            avy
  
            org-appear
            
            evil
            evil-org
            evil-collection
          ];
  
        extraConfig = ''
          (setq inhibit-startup-screen t
            redisplay-dont-pause t
            fast-but-imprecise-scrolling t
            gc-cons-threshold (* 50 1000 1000))
  
          (use-package mood-line
            :config
            (mood-line-mode))
  
          (global-font-lock-mode 1)
          (menu-bar-mode -1)
          (tool-bar-mode -1)
          (scroll-bar-mode -1)
          (tooltip-mode -1)
  
          (use-package vertico
            :init
            (vertico-mode 1))
  
          (use-package orderless
            :custom
            (completion-styles '(orderless basic))
            (completion-category-overrides '((file (styles basic partial-completion)))))
  
          (use-package magit
            :ensure nil
            :bind ("C-x g" . magit-status))
  
          (global-visual-line-mode 1)
          (setq display-line-numbers-type t)
          (global-display-line-numbers-mode 1)
  
          (use-package dashboard
            :ensure nil
            :config
            (setq dashboard-startup-banner 3)
            (setq dashboard-set-heading-icons nil)
            (setq dashboard-set-file-icons nil)
            (setq dashboard-center-content t)
            (setq dashboard-vertically-center-content t)
            (setq dashboard-items '((projects . 5)))
            (add-hook 'dashboard-mode-hook (lambda () (display-line-numbers-mode -1)))
            (dashboard-setup-startup-hook))
  
          (set-face-attribute 'default nil :height 140)
          (load-theme 'modus-vivendi t)
  
          (with-eval-after-load 'org
            (add-to-list 'org-modules 'org-habit)
            (require 'org-habit)
            (setq org-log-into-drawer t))
          
          (use-package org-appear
            :hook (org-mode . org-appear-mode)
            :custom
            (org-appear-autoemphasis t)
            (org-appear-autolinks t)
            (org-appear-autosubmarkers t))
  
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
  
          (use-package olivetti
            :hook (text-mode . olivetti-mode)
            :custom
            (olivetti-body-width 90)) 
 
          (use-package dired-preview
            :ensure t
            :hook (dired-mode . dired-preview-mode)
            :custom
            (dired-preview-delay 0.1)
            (dired-preview-max-size (expt 2 20)))
            
          (use-package evil-org
            :after (evil org)
            :hook (org-mode . evil-org-mode)
            :config
            (require 'evil-org-agenda)
            (evil-org-agenda-set-keys))
  
          (setq evil-want-integration t)
          (setq evil-want-keybinding nil)
          (setq evil-disable-insert-state-bindings t)
          (setq evil-respect-visual-line-mode t)
  
          (setq evil-undo-system 'undo-redo)
  
          (require 'evil)
          (evil-mode 1)
  
          (require 'evil-collection)
          (evil-collection-init)
  
          (let ((tmp (expand-file-name "tmp/" user-emacs-directory)))
            (make-directory tmp t)
            (setq backup-directory-alist `((".*" . ,tmp))
                  auto-save-file-name-transforms `((".*" ,tmp t))
                  lock-file-name-transforms `((".*" ,tmp t))))
  
          (use-package rainbow-delimiters
            :ensure t
            :hook (prog-mode . rainbow-delimiters-mode))
  
          (use-package avy
            :ensure t
            :after evil
            :config
            (setq avy-keys '(?a ?s ?d ?f ?g ?h ?j ?k ?l))
            
            (define-key evil-normal-state-map (kbd "g s s") 'avy-goto-char-timer)
            (define-key evil-normal-state-map (kbd "g s l") 'avy-goto-line)
            (define-key evil-visual-state-map (kbd "g s s") 'avy-goto-char-timer)
            (define-key evil-visual-state-map (kbd "g s l") 'avy-goto-line))
        '';
      };
    })

    (lib.mkIf (cfg.enable && cfg.daemon.enable) {
      services.emacs = {
        enable = true;
        defaultEditor = true;
        startWithUserSession = "graphical";
        client.enable = true;
      };
    })

    (lib.mkIf (cfg.enable && cfg.telega.enable) {
      programs.emacs = {
        extraPackages = epkgs: with epkgs; [
          telega
        ];

        extraConfig = ''
          (require 'telega)
          (telega-notifications-mode 1)
          (setq telega-use-images t)
        '';
      };
    })
    
    (lib.mkIf (cfg.enable && osConfig.systemSettings.soloist.enable) {
      programs.emacs = {
        extraPackages = epkgs: with epkgs; [
          (epkgs.trivialBuild {
            pname = "soloist-panel";
            version = "unstable";
     
            src = pkgs.fetchurl {
              url = "https://raw.githubusercontent.com/tofunotfound/soloist-panel/main/soloist-panel.el";
              hash = "sha256-oLi4r7QLgXJrTT7ZGVc8AX2hZs7VuNd4gV+CyPtY+uQ=";
            };
          })
        ];

        extraConfig = ''
          (require 'soloist-panel)
        '';
      };
    })
  ];
}
