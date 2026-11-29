{ ... }:

{

  xdg.configFile."dunst/scripts/brightness" =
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

      cur=$(brightnessctl get 2>/dev/null || true)
      max=$(brightnessctl max 2>/dev/null || true)
      [[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || exit 0
      pct=$(( cur * 100 / max ))
      if [[ -n "''${TEST_BRIGHTNESS:-}" ]]; then
          pct=$TEST_BRIGHTNESS
      fi

      dunstify -a osd -t 1000 \
          -h int:value:"$pct" \
          -h string:x-dunst-stack-tag:osd \
          "💡 ''${pct}%" || true
    '';
  };

}
