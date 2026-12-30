{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.systemSettings.torrent;
in

{
  options.systemSettings.torrent.enable = lib.mkEnableOption "enable transmission torrent";

  config = lib.mkIf cfg.enable {
    users.users.${config.systemSettings.user}.extraGroups = [ "transmission" ];

    systemd.tmpfiles.rules = [
      "d /srv/torrents 2775 transmission transmission -"
      "d /srv/torrents/downloads 2775 transmission transmission -"
      "d /srv/torrents/incomplete 2775 transmission transmission -"
      "d /srv/torrents/watch 2775 transmission transmission -"
    ];

    services.transmission = {
      enable = true;
      package = pkgs.transmission_4;

      openPeerPorts = true;

      settings = {
        download-dir = "/srv/torrents/downloads";
        incomplete-dir = "/srv/torrents/incomplete";
        incomplete-dir-enabled = true;
        watch-dir = "/srv/torrents/watch";
        watch-dir-enabled = true;

        peer-port = 49164;
        peer-port-random-on-start = false;
        port-forwarding-enabled = true;
        dht-enabled = true;
        pex-enabled = true;
        lpd-enabled = false;
        utp-enabled = true;

        speed-limit-up = 22000;
        speed-limit-up-enabled = true;
        speed-limit-down = 0;
        speed-limit-down-enabled = false;

        peer-limit-global = 300;
        peer-limit-per-torrent = 60;

        encryption = 1;

        rpc-enabled = true;
        rpc-bind-address = "127.0.0.1";
        rpc-port = 9091;
        rpc-whitelist-enabled = false;
        rpc-host-whitelist-enabled = false;

        trash-original-torrent-files = false;
      };
    };

    environment.systemPackages = with pkgs; [
      stig
    ];
  };
}
