{
  config,
  lib,
  pkgs,
  ...
}:

{
  config = {
    time.timeZone = "Europe/Minsk";
    i18n.defaultLocale = "ru_RU.UTF-8";

    nix.settings = {
      trusted-users = [ "@wheel" ];

      experimental-features = [
        "nix-command"
        "flakes"
      ];

      max-jobs = "auto";
      cores = 0;
      http-connections = 50;
      download-buffer-size = 536870912;

      #keep-outputs = true;
      #keep-derivations = true;

      auto-optimise-store = true;

      fallback = true;
      connect-timeout = 5;
      log-lines = 30;
      warn-dirty = false;
    };

    nixpkgs.config.allowUnfree = true;

    environment = {
      systemPackages = with pkgs; [
        home-manager
        emacs
        git
        p7zip
        btop
      ];

      variables.EDITOR = "emacs";
    };

    programs.fish.enable = true;
    environment.shells = [ pkgs.fish ];
    users.defaultUserShell = pkgs.fish;

    boot = {
      loader.systemd-boot.enable = true;
      loader.efi.canTouchEfiVariables = true;
      kernelPackages = pkgs.linuxPackages_latest;
    };

    documentation.nixos.enable = lib.mkForce false;
    programs.nano.enable = lib.mkForce false;
  };
}
