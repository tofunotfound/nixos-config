#!/usr/bin/env bash

set -u

interval="${MUTE_LED_INTERVAL:-0.5}"
state=""

while :; do
  if info=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null); then
    if [[ "$info" == *MUTED* ]]; then
      muted=1
    else
      muted=0
    fi
    if [[ "$muted" != "$state" ]]; then
      brightnessctl --device="platform::mute" set "$muted" >/dev/null 2>&1 || true
      state="$muted"
    fi
  fi
  sleep "$interval"
done
