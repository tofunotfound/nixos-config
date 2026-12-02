{ config, osConfig, lib, pkgs, ... }:

let
  cfg = config.userSettings.polybar;

  stylix = osConfig.systemSettings.stylix.enable;

  colors =
    if stylix then
      let
        inherit (config.lib.stylix.colors.withHashtag)
          base00 base01 base04 base05 base08 base0D;
      in
      {
        background = base01;
        foreground = base05;
        dim = base04;
        accent = base0D;
        alert = base08;
        warning = "#ffd166";
        critical = "#ff6b6b";
        charging = "#4ade80";
        black = base00;
      }
    else
      {
        background = "#000000";
        foreground = "#e6d9f2";
        dim = "#4a3a5c";
        accent = "#a78bfa";
        alert = "#ff7eb6";
        warning = "#ffd166";
        critical = "#ff6b6b";
        charging = "#4ade80";
        black = "#000000";
      };

  font =
    if stylix then config.stylix.fonts.monospace.name
    else "JetBrainsMono Nerd Font";

  package = pkgs.polybar.override
  {
    i3Support = true;
    pulseSupport = true;
    iwSupport = true;
  };
in

{
  options.userSettings.polybar.enable = lib.mkEnableOption "enable polybar";

  config = lib.mkIf cfg.enable
  {
    xsession.windowManager.i3.config.startup = lib.mkIf (osConfig.systemSettings.wm == "i3")
    [
      { command = "systemctl --user restart polybar.service"; always = true; notification = false; }
    ];

    services.polybar =
    {
      enable = true;
      inherit package;

      script =
      ''
        polybar main &
      '';

      settings =
      {
        "bar/main" =
        {
          width = "100%";
          height = "30";
          radius = 0;

          background = colors.background;
          foreground = colors.foreground;
          line-size = 2;
          line-color = colors.accent;

          padding-left = 0;
          padding-right = 1;
          module-margin = 1;

          font-0 = "${font}:size=13;2";

          fixed-center = true;
          bottom = true;
          enable-ipc = true;

          modules-left = "i3";
          modules-center = "date";
          modules-right = "cpu memory pulseaudio battery0 battery1 network";
        };

        "module/i3" =
        {
          type = "internal/i3";
          format = "<label-state> <label-mode>";
          index-sort = true;
          pin-workspaces = false;
          enable-click = false;
          enable-scroll = true;
          label-mode = "%mode%";
          label-mode-background = colors.alert;
          label-mode-foreground = colors.black;

          label-focused = "%index%";
          label-focused-background = colors.accent;
          label-focused-foreground = colors.black;
          label-focused-padding = 2;

          label-visible = "%index%";
          label-visible-foreground = colors.foreground;
          label-visible-padding = 2;

          label-unfocused = "%index%";
          label-unfocused-foreground = colors.dim;
          label-unfocused-padding = 2;

          label-urgent = "%index%";
          label-urgent-background = colors.alert;
          label-urgent-foreground = colors.black;
          label-urgent-padding = 2;
        };

        "module/date" =
        {
          type = "internal/date";
          interval = 1;
          date = "%a %d %b %Y";
          date-alt = "%A %d %B %Y";
          time = "%H:%M";
          time-alt = "%H:%M:%S";
          label = "%time%  %date%";
        };

        "module/cpu" =
        {
          type = "internal/cpu";
          interval = 1;
          warn-percentage = 76;
          label = "  %percentage%%";
          label-foreground = colors.foreground;
          format-warn = "<label-warn>";
          label-warn = "  %percentage%%";
          label-warn-foreground = colors.warning;
        };

        "module/memory" =
        {
          type = "internal/memory";
          interval = 2;
          warn-percentage = 90;
          label = "  %percentage_used%%";
          label-warn = "  %percentage_used%%";
          label-warn-foreground = colors.warning;
        };

        "module/pulseaudio" =
        {
          type = "internal/pulseaudio";
          format-volume = "<ramp-volume> <label-volume>";
          format-muted = "<label-muted>";
          label-volume = "%percentage%%";
          ramp-volume-0 = "󰕿";
          ramp-volume-1 = "󰖀";
          ramp-volume-2 = "󰕾";
          label-muted = "󰖁 %percentage%%";
          label-muted-foreground = colors.warning;
        };

        "module/battery0" =
        {
          type = "internal/battery";
          battery = "BAT0";
          adapter = "AC";
          poll-interval = 1;
          low-at = 15;
          format-charging = "<animation-charging> <label-charging>";
          format-charging-foreground = colors.charging;
          format-discharging = "<ramp-capacity> <label-discharging>";
          format-low = "<ramp-capacity> <label-low>";
          ramp-capacity-0 = "󰁺";
          ramp-capacity-1 = "󰁼";
          ramp-capacity-2 = "󰁾";
          ramp-capacity-3 = "󰂀";
          ramp-capacity-4 = "󰁹";
          format-full = "<ramp-capacity> <label-full>";
          animation-charging-0 = "󰂆";
          animation-charging-1 = "󰂈";
          animation-charging-2 = "󰂉";
          animation-charging-3 = "󰂊";
          animation-charging-4 = "󰂅";
          label-charging = "%percentage%%";
          label-discharging = "%percentage%%";
          label-full = "%percentage%%";
          label-low = "%percentage%%";
          label-low-foreground = colors.critical;
        };

        "module/battery1" =
        {
          type = "internal/battery";
          battery = "BAT1";
          adapter = "AC";
          poll-interval = 1;
          low-at = 15;
          format-charging = "<animation-charging> <label-charging>";
          format-charging-foreground = colors.charging;
          format-discharging = "<ramp-capacity> <label-discharging>";
          format-low = "<ramp-capacity> <label-low>";
          ramp-capacity-0 = "󰁺";
          ramp-capacity-1 = "󰁼";
          ramp-capacity-2 = "󰁾";
          ramp-capacity-3 = "󰂀";
          ramp-capacity-4 = "󰁹";
          format-full = "<ramp-capacity> <label-full>";
          animation-charging-0 = "󰂆";
          animation-charging-1 = "󰂈";
          animation-charging-2 = "󰂉";
          animation-charging-3 = "󰂊";
          animation-charging-4 = "󰂅";
          label-charging = "%percentage%%";
          label-discharging = "%percentage%%";
          label-full = "%percentage%%";
          label-low = "%percentage%%";
          label-low-foreground = colors.critical;
        };

        "module/network" =
        { type = "internal/network";
          interface-type = "wireless";
          interval = 3;
          format-connected = "<ramp-signal>";
          format-disconnected = "<label-disconnected>";
          ramp-signal-0 = "󰤯 ";
          ramp-signal-1 = "󰤟 ";
          ramp-signal-2 = "󰤢 ";
          ramp-signal-3 = "󰤥 ";
          ramp-signal-4 = "󰤨 ";
          label-disconnected = "󰤫 ";
          label-disconnected-foreground = colors.alert;
        };
      };
    };

    systemd.user.services.polybar =
    {
      Service.ExecStartPre =
      [
        "-${pkgs.procps}/bin/pkill -x i3bar"
        "-${pkgs.procps}/bin/pkill -x i3blocks"
      ];

      Install.WantedBy = lib.mkForce [ "graphical-session.target" ];
    };
  };
}
