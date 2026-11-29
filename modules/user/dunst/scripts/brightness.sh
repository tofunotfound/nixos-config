#!/usr/bin/env bash

set -euo pipefail

cur=$(brightnessctl get 2>/dev/null || true)
max=$(brightnessctl max 2>/dev/null || true)
[[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || exit 0
pct=$(( cur * 100 / max ))
if [[ -n "${TEST_BRIGHTNESS:-}" ]]; then
  pct=$TEST_BRIGHTNESS
fi

dunstify -a osd -t 1000 \
  -h int:value:"$pct" \
  -h string:x-dunst-stack-tag:osd \
  "💡 ${pct}%" || true
