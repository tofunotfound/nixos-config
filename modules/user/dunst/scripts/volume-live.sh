#!/usr/bin/env bash

set -uo pipefail

conf_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dunst-scripts"
pid_file="$conf_dir/.volume-live.pid"
id_file="$conf_dir/.volume-live-id"
script="${VOLUME_LIVE_SCRIPT:-$HOME/.config/dunst/scripts/volume}"
interval="${VOLUME_LIVE_INTERVAL:-0.1}"

close_notification() {
  if [[ -r "$id_file" ]]; then
    id=$(head -n1 "$id_file")
    if [[ "$id" =~ ^[0-9]+$ ]]; then
      dunstctl close "$id" >/dev/null 2>&1 || true
    fi
    rm -f "$id_file"
  fi
}

stop() {
  if [[ -r "$pid_file" ]]; then
    pid=$(head -n1 "$pid_file")
    if [[ "$pid" =~ ^[0-9]+$ ]]; then
      kill "$pid" >/dev/null 2>&1 || true
    fi
    rm -f "$pid_file"
  fi
  close_notification
}

if [[ "${1:-}" == stop ]]; then
  stop
  exit 0
fi

mkdir -p "$conf_dir"
stop

(
  trap 'close_notification; rm -f "$pid_file"; exit 0' INT TERM
  while :; do
    id=$(PRINT_ID=1 LIVE_VOLUME=1 "$script" 2>/dev/null || true)
    if [[ "$id" =~ ^[0-9]+$ ]]; then
      printf '%s\n' "$id" > "$id_file"
    fi
    sleep "$interval"
  done
) &

printf '%s\n' "$!" > "$pid_file"
