{ config, osConfig, lib, pkgs, ... }:

let
  cfg = config.userSettings.i3;
in

{
  options.userSettings.i3.enable = lib.mkEnableOption "enable i3";

  config = lib.mkIf cfg.enable
  {
    xsession =
    {
      windowManager.i3 =
      {
        enable = true;

        config =

          let
            mod = "Mod4";
          in

        {
          modifier = mod;

          window.titlebar = false;

          defaultWorkspace = "workspace number 1";

          keybindings =
          {
            "${mod}+h" = "focus left";
            "${mod}+j" = "focus down";
            "${mod}+k" = "focus up";
            "${mod}+l" = "focus right";

            "${mod}+Shift+h" = "move left";
            "${mod}+Shift+j" = "move down";
            "${mod}+Shift+k" = "move up";
            "${mod}+Shift+l" = "move right";

            "${mod}+1" = "workspace number 1";
            "${mod}+2" = "workspace number 2";
            "${mod}+3" = "workspace number 3";
            "${mod}+4" = "workspace number 4";
            "${mod}+5" = "workspace number 5";
            "${mod}+6" = "workspace number 6";
            "${mod}+7" = "workspace number 7";
            "${mod}+8" = "workspace number 8";
            "${mod}+9" = "workspace number 9";
            "${mod}+0" = "workspace number 10";

            "${mod}+Shift+1" = "move container to workspace number 1";
            "${mod}+Shift+2" = "move container to workspace number 2";
            "${mod}+Shift+3" = "move container to workspace number 3";
            "${mod}+Shift+4" = "move container to workspace number 4";
            "${mod}+Shift+5" = "move container to workspace number 5";
            "${mod}+Shift+6" = "move container to workspace number 6";
            "${mod}+Shift+7" = "move container to workspace number 7";
            "${mod}+Shift+8" = "move container to workspace number 8";
            "${mod}+Shift+9" = "move container to workspace number 9";
            "${mod}+Shift+0" = "move container to workspace number 10";

            "${mod}+Return" = "exec i3-sensible-terminal";

            "${mod}+q" = "kill";
            "${mod}+n" = "split v";
            "${mod}+m" = "split h";
            "${mod}+period" = "fullscreen toggle";
            "${mod}+y" = "layout stacking";
            "${mod}+u" = "layout toggle split";
            "${mod}+i" = "layout tabbed";
            "${mod}+f" = "floating toggle";

            "${mod}+Shift+r" = "restart";
            "${mod}+Shift+e" = "exec i3-nagbar -t \"Warning\" -m \"EXIT??\" -B \"Yes\" \"i3-msg exit\"}";

            "${mod} + comma" = "exec rofi -show drun";
            "${mod} + o" = "exec ~/.config/rofi/scripts/calendar";
            "${mod} + b" = "exec FORCE_BATTERY=1 ~/.config/dunst/scripts/battery";

            "Print" = "exec bash -c 'mkdir -p ~/media/screenshots && maim -s -u | tee ~/media/screenshots/$(date +%Y-%m-%d_%H-%M-%S).png | xclip -selection clipboard -t image/png'";
            "Shift+Print" = "exec bash -c 'mkdir -p ~/media/screenshots && maim -u | tee ~/media/screenshots/$(date +%Y-%m-%d_%H-%M-%S).png | xclip -selection clipboard -t image/png'";

            "${mod}+x" = "exec warpd --hint";
            "${mod}+c" = "exec warpd --normal";
            "${mod}+g" = "exec warpd --grid";

            "XF86AudioRaiseVolume" = "exec wpctl set-volume @DEFAULT_SINK@ 5%+ && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume";
            "XF86AudioLowerVolume" = "exec wpctl set-volume @DEFAULT_SINK@ 5%- && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume";
            "XF86AudioMute" = "exec wpctl set-mute @DEFAULT_SINK@ toggle && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume";
            "XF86AudioMicMute" = "exec wpctl set-mute @DEFAULT_SOURCE@ toggle && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume mic";

            "XF86MonBrightnessUp" = "exec brightnessctl set +5% && ~/.config/dunst/scripts/brightness";
            "XF86MonBrightnessDown" = "exec brightnessctl set 5%- && ~/.config/dunst/scripts/brightness";
            "XF86Display" = ''exec sh -c '[ "$(brightnessctl get)" -gt 0 ] && brightnessctl get > /tmp/brightness_back && brightnessctl set 0 || brightnessctl set "$(cat /tmp/brightness_back)"' && ~/.config/dunst/scripts/brightness'';

            "XF86AudioNext" = "exec playerctl next";
            "XF86AudioPrev" = "exec playerctl previous";
            "XF86AudioPlay" = "exec playerctl play-pause";
          };

          keybindings =
          {
            "${mod}+r" = ''mode "resize"'';
            "${mod}+p" = ''exec ~/.config/dunst/scripts/volume-live start, mode "audio"'';
          };

          modes =
          {
            resize =
            {
              "h" = "resize shrink width 10 px or 10 ppt";
              "j" = "resize shrink height 10 px or 10 ppt";
              "k" = "resize grow height 10 px or 10 ppt";
              "l" = "resize grow width 10 px or 10 ppt";

              "Escape" = ''mode "default"'';
              "Return" = ''mode "default"'';
              "${mod}+r" = ''mode "default"'';
            };

            audio =
            {
              "h" = "exec playerctl previous";
              "j" = "exec wpctl set-volume @DEFAULT_SINK@ 5%- && pkill -RTMIN+10 i3blocks";
              "k" = "exec wpctl set-volume @DEFAULT_SINK@ 5%+ && pkill -RTMIN+10 i3blocks";
              "l" = "exec playerctl next";
              "space" = "exec playerctl play-pause";

              "Escape" = ''exec ~/.config/dunst/scripts/volume-live stop, mode "default"'';
              "Return" = ''exec ~/.config/dunst/scripts/volume-live stop, mode "default"'';
              "${mod}+p" = ''exec ~/.config/dunst/scripts/volume-live stop, mode "default"'';
            };
          };

          bars =
          [{
            statusCommand = "${pkgs.i3blocks}/bin/i3blocks -c ~/.config/i3blocks/config";
            extraConfig =
            ''
              bindsym button1 nop
              #bindsym button4 nop
              #bindsym button5 nop
            '';

            colors = lib.mkIf osConfig.systemSettings.stylix.enable
            (

              let
                cfg = config.lib.stylix.colors.withHashtag;
              in

            {
              background = cfg.base01;
              statusline = cfg.base05;
              separator = cfg.base03;

              focusedWorkspace =
              {
                border = cfg.base0D;
                background = cfg.base01;
                text = cfg.base07;
              };
              activeWorkspace =
              {
                border = cfg.base03;
                background = cfg.base01;
                text = cfg.base05;
              };
              inactiveWorkspace =
              {
                border = cfg.base01;
                background = cfg.base01;
                text = cfg.base04;
              };
              urgentWorkspace =
              {
                border = cfg.base08;
                background = cfg.base08;
                text = cfg.base00;
              };
            });

            fonts = config.stylix.targets.i3.exportedBarConfig.fonts;
          }];

          startup =
          [
            { command = "dex --autostart --environment i3"; notification = false; }
            { command = "setxkbmap -layout 'us,ru' -option 'grp:win_space_toggle'"; always = true; notification = false; }
            { command = "-merge ~/.Xresources"; notification = false; }
          ];
        };
      };
    };
  };
}
