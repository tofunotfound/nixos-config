#!/usr/bin/env bash

set -euo pipefail

truncate_text() {
  local text="${1}"
  local max="${2}"
  if (( ${#text} > max )); then
    printf '%s…' "${text:0:max-1}"
  else
    printf '%s' "${text}"
  fi
}

escape_markup() {
  printf '%s' "${1}" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

sink=@DEFAULT_AUDIO_SINK@
icon="🔊"
label=""
if [[ "${1:-}" == mic ]]; then
  sink=@DEFAULT_AUDIO_SOURCE@
  icon="🎤"
  label="Mic "
fi

args=(-a osd -t 1000 -h string:x-dunst-stack-tag:osd)
message=""
if [[ -n "${TEST_MUTED:-}" ]]; then
  message="${icon} ${label}Muted"
else
  info=$(wpctl get-volume "$sink" 2>/dev/null || true)
  if [[ -n "$info" ]]; then
    if [[ "$info" == *MUTED* ]]; then
      message="${icon} ${label}Muted"
    else
      vol=$(awk '{print int($2*100+0.5)}' <<< "$info")
      if [[ -n "${TEST_VOLUME:-}" ]]; then
        vol=$TEST_VOLUME
      fi
      args+=(-h int:value:"$vol")
      message="${icon} ${vol}%"
    fi
  fi
fi

body=""
if [[ "${1:-}" != mic ]]; then
  sep=$'\x1f'
  pl=""
  for p in $(playerctl -l 2>/dev/null || true); do
    if [[ "$(playerctl -p "$p" status 2>/dev/null || true)" == "Playing" ]]; then
      pl="$p"
      break
    fi
  done
  [[ -n "$pl" ]] || pl=$(playerctl -l 2>/dev/null | head -n1 || true)

  if [[ -n "$pl" ]]; then
    IFS="$sep" read -r status artist title <<<"$(playerctl -p "$pl" metadata --format "{{status}}${sep}{{artist}}${sep}{{title}}" 2>/dev/null || true)"
    case "$status" in
      Playing)
        status="Playing"
        ;;
      Paused)
        status="Paused"
        ;;
      *)
        status="Stopped"
        ;;
    esac
    artist="${artist:-Unknown artist}"
    title="${title:-Unknown title}"
    title=$(truncate_text "$title" 24)
    avail=$(( 34 - ${#status} - 2 ))
    track="$title"
    rest=$(( avail - ${#title} - 3 ))
    if (( rest >= 6 )); then
      artist=$(truncate_text "$artist" "$rest")
      track="${artist} — ${title}"
    fi
    track=$(escape_markup "$track")
    body="<b>${status}</b>  ${track}"
  fi
fi

if [[ -n "$message" ]]; then
  notify_args=("${args[@]}" "$message")
  if [[ -n "$body" ]]; then
    notify_args+=("$body")
  fi
  if [[ -n "${PRINT_ID:-}" ]]; then
    id=$(dunstify -p "${notify_args[@]}" || true)
    printf '%s\n' "$id"
  else
    dunstify "${notify_args[@]}" || true
  fi
fi

if [[ -z "${LIVE_VOLUME:-}" ]]; then
  if wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q "MUTED"; then
    brightnessctl --device="platform::mute" set 1 >/dev/null 2>&1 || true
  else
    brightnessctl --device="platform::mute" set 0 >/dev/null 2>&1 || true
  fi
fi
