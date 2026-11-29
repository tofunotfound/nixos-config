#!/usr/bin/env bash

set -euo pipefail

conf_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dunst-scripts"
mkdir -p "$conf_dir"
state_file="$conf_dir/.battery-notified"
id_file="$conf_dir/.battery-osd-id"

force=${FORCE_BATTERY:-}

if [[ -n "$force" && -r "$id_file" ]]; then
  id=$(head -n1 "$id_file")
  ts=$(sed -n '2p' "$id_file")
  now_ts=$(date +%s)
  if [[ "$id" =~ ^[0-9]+$ && "$ts" =~ ^[0-9]+$ ]] && (( now_ts - ts < 10 )); then
    dunstctl close "$id" >/dev/null 2>&1 || true
    rm -f "$id_file"
    exit 0
  fi
fi

palette="$HOME/.config/stylix/palette.json"
base08=$(sed -n 's/.*"base08"[[:space:]]*:[[:space:]]*"\([0-9a-fA-F]\{6\}\)".*/\1/p' "$palette" 2>/dev/null | head -n1)
color_args=()
if [[ -n "$base08" ]]; then
  color_args=(-h string:fgcolor:"#$base08" -h string:frcolor:"#$base08")
fi

if [[ -n "${TEST_BATTERY:-}" ]]; then
  pct=$TEST_BATTERY
else
  if [[ -z "$force" ]]; then
    ac_on=0
    for dev in /sys/class/power_supply/*; do
      [[ -r "$dev/online" ]] || continue
      type=$(cat "$dev/type" 2>/dev/null || true)
      case "$type" in
        Mains|AC|USB) [[ "$(cat "$dev/online" 2>/dev/null || true)" == 1 ]] && ac_on=1 ;;
      esac
    done
    if [[ "$ac_on" -eq 1 ]]; then
      rm -f "$state_file"
      exit 0
    fi
  fi

  now=0
  full=0
  for b in /sys/class/power_supply/BAT*; do
    [[ -d "$b" ]] || continue
    n=$(head -n1 "$b/energy_now" 2>/dev/null || head -n1 "$b/charge_now" 2>/dev/null || true)
    f=$(head -n1 "$b/energy_full" 2>/dev/null || head -n1 "$b/charge_full" 2>/dev/null || true)
    [[ "$n" =~ ^[0-9]+$ ]] && now=$(( now + n ))
    [[ "$f" =~ ^[0-9]+$ ]] && full=$(( full + f ))
  done
  [[ "$full" -gt 0 ]] || exit 0
  pct=$(( now * 100 / full ))
fi

level=0
urgency=normal
if (( pct <= 5 )); then
  urgency=critical
fi

if [[ -z "$force" ]]; then
  if (( pct <= 5 )); then
    level=5
  elif (( pct <= 15 )); then
    level=15
  else
    rm -f "$state_file"
    exit 0
  fi
  if [[ -z "${TEST_BATTERY:-}" ]]; then
    [[ "$(cat "$state_file" 2>/dev/null || true)" == "$level" ]] && exit 0
  fi
fi

text="Low battery: ${pct}%"
if [[ -n "$force" ]]; then
  text="Battery: ${pct}%"
fi

id=$(dunstify -p -a osd -u "$urgency" -t 10000 \
  "${color_args[@]}" \
  -h string:x-dunst-stack-tag:osd \
  "$text" || true)
if [[ "$id" =~ ^[0-9]+$ ]]; then
  printf '%s\n%s\n' "$id" "$(date +%s)" > "$id_file"
fi

if [[ -z "$force" && -z "${TEST_BATTERY:-}" ]]; then
  printf '%s\n' "$level" > "$state_file"
fi
