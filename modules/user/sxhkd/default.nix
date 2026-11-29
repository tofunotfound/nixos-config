{ config, lib, pkgs, ... }:

let
  cfg = config.myHomeModules.services.sxhkd;
in

{

  options.myHomeModules.services.sxhkd.enable = lib.mkEnableOption "enable sxhkd";

  config = lib.mkIf cfg.enable
  { services.sxhkd =
    { enable = true;

      keybindings =
      { "XF86Audio{Raise,Lower}Volume" = "wpctl set-volume @DEFAULT_SINK@ {5%+,5%-} && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume";
        "XF86AudioMute" = "wpctl set-mute @DEFAULT_SINK@ toggle && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume";
        "XF86AudioMicMute" = "wpctl set-mute @DEFAULT_SOURCE@ toggle && pkill -RTMIN+10 i3blocks && ~/.config/dunst/scripts/volume mic";
        "XF86MonBrightness{Up,Down}" = "brightnessctl set {+5%,5%-} && ~/.config/dunst/scripts/brightness";
        "XF86Display" = "sh -c '[ \"$(brightnessctl get)\" -gt 0 ] && brightnessctl get > /tmp/brightness_back && brightnessctl set 0 || brightnessctl set \"$(cat /tmp/brightness_back)\"' && ~/.config/dunst/scripts/brightness";
        "XF86Audio{Next,Prev,Play}" = "playerctl {next,previous,play-pause}";

        "super + {_,shift} + {h,j,k,l}" = "i3-msg {focus,move}{left,down,up,right}";
        "super + {_,shift} + {1-9,0}" = "i3-msg {workspace number,move container to workspace number}{1-9,10}";
        "super + {m,n,period,y,i,u,q}" = "i3-msg {split h,split v,fullscreen toggle,layout stacking,layout tabbed,layout toggle split,kill}";
        "super + f" = "i3-msg floating toggle";
        "super + ctrl {h,k,j,l} " = "i3-msg {resize shrink width 10 px or 10 ppt, resize grow height 10 px or 10 ppt, resize shrink height 10 px or 10 ppt, resize grow width 10 px or 10 ppt}";
        "super + shift {c,r,e}" = "{i3-msg reload, pkill sxhkd && i3-msg restart, i3-nagbar -t \"Warning\" -m \"EXIT??\" -B \"Yes\" \"i3-msg exit\"}";

        "super + comma" = "rofi -show drun -show-icons";
        "super + p" = "~/.config/rofi/scripts/player.sh";
        "super + o" = "~/.config/rofi/scripts/calendar.sh";
        "super + b" = "FORCE_BATTERY=1 ~/.config/dunst/scripts/battery";

        "Print" = "bash -c 'maim -s | xclip -selection clipboard -t image/png'";

        "super + Return" = "i3-sensible-terminal";

        "super + {x,c,g}" = "warpd {--hint,--normal,--grid}";
      };
    };
  };

}
