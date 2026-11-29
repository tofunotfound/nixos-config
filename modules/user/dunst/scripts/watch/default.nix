{ ... }:

{

  xdg.configFile."dunst/scripts/watch" =
  { executable = true;

    text =
    ''#!/usr/bin/env bash

      set -uo pipefail
      cd -- "$(dirname -- "$0")" || exit 1

      interval=''${INTERVAL:-0.5}

      get_sink() { wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true; }
      get_mic()  { wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true; }
      get_br()   { brightnessctl get 2>/dev/null || true; }

      run() {
          if [[ -n "''${DRY_RUN:-}" ]]; then
              printf '  -> %s\n' "$*"
          else
              "$@"
          fi
      }

      sink_prev=$(get_sink)
      mic_prev=$(get_mic)
      br_prev=$(get_br)

      if [[ -n "''${NOTIFY_FIRST:-}" ]]; then
          [[ -n "$sink_prev" ]] && run ./volume.sh
          [[ -n "$mic_prev" ]] && run ./volume.sh mic
          [[ -n "$br_prev" ]] && run ./brightness.sh
      fi

      printf 'Listening: %s c. Ctrl+C to exit.\n' "$interval"
      trap 'printf "\\nStopped.\\n"; exit 0' INT TERM

      while :; do
          sleep "$interval"

          sink=$(get_sink)
          if [[ "$sink" != "$sink_prev" ]]; then
              printf '[%s] Sound: %s -> %s\n' "$(date +%T)" "''${sink_prev:-<none>}" "''${sink:-<none>}"
              [[ -n "$sink" ]] && run ./volume.sh
              sink_prev=$sink
          fi

          mic=$(get_mic)
          if [[ "$mic" != "$mic_prev" ]]; then
              printf '[%s] Mic: %s -> %s\n' "$(date +%T)" "''${mic_prev:-<none>}" "''${mic:-<none>}"
              [[ -n "$mic" ]] && run ./volume.sh mic
              mic_prev=$mic
          fi

          br=$(get_br)
          if [[ "$br" != "$br_prev" ]]; then
              printf '[%s] Brightness: %s -> %s\n' "$(date +%T)" "''${br_prev:-<none>}" "''${br:-<none>}"
              [[ -n "$br" ]] && run ./brightness.sh
              br_prev=$br
          fi
      done
    '';
  };

}
