{ ... }:

{

  xdg.configFile."dunst/scripts/volume" =
  { executable = true;

    text =
    ''#!/usr/bin/env bash

      set -euo pipefail

      conf_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/dunst-scripts"
      mkdir -p "$conf_dir"
      position_conf="$conf_dir/position.conf"
      position_stamp="$conf_dir/position.height"

      h=$(xrandr --current 2>/dev/null | awk '/ connected primary/ && match($0, /[0-9]+x[0-9]+/) { s=substr($0, RSTART, RLENGTH); split(s, a, "x"); print a[2]; exit }')
      [[ -n "$h" ]] || h=$(xrandr --current 2>/dev/null | awk '/ connected/ && match($0, /[0-9]+x[0-9]+/) { s=substr($0, RSTART, RLENGTH); split(s, a, "x"); print a[2]; exit }')
      [[ -n "$h" ]] || h=$(xdpyinfo 2>/dev/null | awk '/dimensions:/ { split($2, a, "x"); print a[2]; exit }')

      if [[ "$h" =~ ^[0-9]+$ ]]; then
          dpi=$(xrdb -query 2>/dev/null | awk '/Xft\.dpi:/ {print $2; exit}')
          [[ "$dpi" =~ ^[0-9]+([.][0-9]+)?$ ]] || dpi=$(xdpyinfo 2>/dev/null | awk '/resolution:/ {split($2, a, "x"); print a[1]; exit}')
          [[ "$dpi" =~ ^[0-9]+([.][0-9]+)?$ ]] || dpi=96
          y=$(awk -v h="$h" -v dpi="$dpi" 'BEGIN { s=(dpi>96?dpi/96:1); v=h/(3*s)-60; if(v<0)v=0; printf "%d",v }')
          if [[ "$(cat "$position_stamp" 2>/dev/null || true)" != "$y" ]]; then
              printf '[global]\norigin="bottom-center"\noffset=(0, %s)\n' "$y" > "$position_conf"
              dunstctl reload "$HOME/.config/dunst/dunstrc" "$position_conf" >/dev/null 2>&1 || true
              printf '%s\n' "$y" > "$position_stamp"
          fi
      fi

      sink=@DEFAULT_AUDIO_SINK@
      icon="🔊"
      label=""
      if [[ "''${1:-}" == mic ]]; then
          sink=@DEFAULT_AUDIO_SOURCE@
          icon="🎤"
          label="Mic "
      fi

      args=(-a osd -t 1000 -h string:x-dunst-stack-tag:osd)
      message=""
      if [[ -n "''${TEST_MUTED:-}" ]]; then
          message="''${icon} ''${label}Muted"
      else
          info=$(wpctl get-volume "$sink" 2>/dev/null || true)
          if [[ -n "$info" ]]; then
              if [[ "$info" == *MUTED* ]]; then
                  message="''${icon} ''${label}Muted"
              else
                  vol=$(awk '{print int($2*100+0.5)}' <<< "$info")
                  [[ -n "''${TEST_VOLUME:-}" ]] && vol=$TEST_VOLUME
                  args+=(-h int:value:"$vol")
                  message="''${icon} ''${vol}%"
              fi
          fi
      fi

      if [[ -n "$message" ]]; then
          dunstify "''${args[@]}" "$message" || true
      fi

      if wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q "MUTED"; then
          brightnessctl --device="platform::mute" set 1 >/dev/null 2>&1 || true
      else
          brightnessctl --device="platform::mute" set 0 >/dev/null 2>&1 || true
      fi
    '';
  };

}
