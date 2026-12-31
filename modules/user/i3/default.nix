{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.userSettings.i3;
in

{
  options.userSettings.i3.enable = lib.mkEnableOption "enable i3";

  config = lib.mkIf cfg.enable {
    xsession = {
      windowManager.i3 = {
        enable = true;

        config =

          let
            mod = "Mod4";

            run = cmd: "exec --no-startup-id ${cmd}";
          in

          {
            modifier = mod;

            window.titlebar = false;

            defaultWorkspace = "workspace number 1";

            keybindings = {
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

              "${mod}+e" = run "emacsclient -c -e '(dashboard-open)'";
              "${mod}+Return" = run "emacsclient -c -e '(vterm t)'";

              "${mod}+Shift+Return" = run "st";

              "${mod}+q" = "kill";
              "${mod}+f" = "fullscreen toggle";

              "${mod}+n" = "split v";
              "${mod}+m" = "split h";

              "${mod}+y" = "layout stacking";
              "${mod}+u" = "layout toggle split";
              "${mod}+i" = "layout tabbed";

              "${mod}+Shift+r" = "restart";
              "${mod}+Shift+e" = run "i3-nagbar -t \"Warning\" -m \"EXIT??\" -B \"Yes\" \"i3-msg exit\"";

              "${mod}+comma" = run "rofi -show drun";

              "${mod}+o" = run "~/.config/rofi/scripts/calendar";
              "${mod}+b" = run "FORCE_BATTERY=1 ~/.config/dunst/scripts/battery";

              "${mod}+s" = run "bash -c 'maim -s -u | tee ~/media/screenshots/$(date +%Y-%m-%d_%H-%M-%S).png | xclip -selection clipboard -t image/png'";
              "${mod}+Shift+s" = run "bash -c 'maim -u | tee ~/media/screenshots/$(date +%Y-%m-%d_%H-%M-%S).png | xclip -selection clipboard -t image/png'";

              "${mod}+c" = run "warpd --normal";
              "${mod}+g" = run "warpd --grid";
              "${mod}+x" = run "warpd --hint";
              "${mod}+z" = run "warpd --hint2";

              "${mod}+Ctrl+h" = "resize shrink width 10 px or 10 ppt";
              "${mod}+Ctrl+j" = "resize shrink height 10 px or 10 ppt";
              "${mod}+Ctrl+k" = "resize grow height 10 px or 10 ppt";
              "${mod}+Ctrl+l" = "resize grow width 10 px or 10 ppt";

              "XF86AudioRaiseVolume" = run "wpctl set-volume @DEFAULT_SINK@ 5%+ && ~/.config/dunst/scripts/volume";
              "XF86AudioLowerVolume" = run "wpctl set-volume @DEFAULT_SINK@ 5%- && ~/.config/dunst/scripts/volume";
              "XF86AudioMute" = run "wpctl set-mute @DEFAULT_SINK@ toggle && ~/.config/dunst/scripts/volume";
              "XF86AudioMicMute" = run "wpctl set-mute @DEFAULT_SOURCE@ toggle";

              "XF86MonBrightnessUp" = run "brightnessctl set +5% && ~/.config/dunst/scripts/brightness";
              "XF86MonBrightnessDown" = run "brightnessctl set 5%- && ~/.config/dunst/scripts/brightness";
              "XF86Display" = run ''sh -c '[ "$(brightnessctl get)" -gt 0 ] && brightnessctl get > /tmp/brightness_back && brightnessctl set 0 || brightnessctl set "$(cat /tmp/brightness_back)"' && ~/.config/dunst/scripts/brightness'';

              "XF86AudioNext" = run "playerctl next";
              "XF86AudioPrev" = run "playerctl previous";
              "XF86AudioPlay" = run "playerctl play-pause";

              #"${mod}+f" = "floating toggle";
            };

            keybindings = {
              "${mod}+p" = ''mode "audio"'';
            };

            modes = {
              audio = {
                "h" = run "playerctl previous && ~/.config/dunst/scripts/volume";
                "j" = run "wpctl set-volume @DEFAULT_SINK@ 5%- && ~/.config/dunst/scripts/volume";
                "k" = run "wpctl set-volume @DEFAULT_SINK@ 5%+ && ~/.config/dunst/scripts/volume";
                "l" = run "playerctl next && ~/.config/dunst/scripts/volume";
                "m" = run "wpctl set-mute @DEFAULT_SINK@ toggle && ~/.config/dunst/scripts/volume && ~/.config/dunst/scripts/volume";
                "space" = run "playerctl play-pause && ~/.config/dunst/scripts/volume";

                "Escape" = ''mode "default"'';
                "Return" = ''mode "default"'';
                "${mod}+p" = ''mode "default"'';
              };
            };

            bars = lib.mkForce [ ];

            startup = [
              {
                command = "dex --autostart --environment i3";
                notification = false;
              }
              {
                command = "-merge ~/.Xresources";
                notification = false;
              }
              {
                command = "xinput disable 'Synaptics TM3276-022'";
                notification = false;
              }
              {
                command = "xinput disable 'TPPS/2 IBM TrackPoint'";
                notification = false;
              }
            ];
          };
      };
    };
  };
}
