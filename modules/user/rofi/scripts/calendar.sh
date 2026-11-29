#!/usr/bin/env bash

set -u

state_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-calendar-state"

build_calendar() {
  local m="${1}"
  local y="${2}"
  local today
  local out

  if ! out=$(cal -m "${m}" "${y}" 2>/dev/null); then
    return 1
  fi

  if [[ "${m}" -eq "$(date +%-m)" && "${y}" -eq "$(date +%Y)" ]]; then
    today=$(date +%-d)
    out=$(printf '%s\n' "${out}" | awk \
      -v day="${today}" \
      -v tag_open="<span foreground='#ffffff' weight='bold'>" \
      -v tag_close="</span>" '
      NR <= 2 { print; next }
      {
        line = $0
        for (i = 0; i < 7; i++) {
          pos = i * 3 + 1
          cell = substr(line, pos, 2)
          if (cell ~ /[0-9]/ && cell + 0 == day) {
            line = substr(line, 1, pos - 1) tag_open cell tag_close substr(line, pos + 2)
            break
          }
        }
        print line
      }
    ')
  fi

  out=$(printf '%s\n' "${out}" | awk '
    NR == 1 {
      sub(/^[[:space:]]+/, "")
      sub(/[[:space:]]+$/, "")
    }
    { print }
  ')

  printf '%s' "${out}"
}

script_path=$(readlink -f "$0")

if [[ -z "${ROFI_RETV:-}" ]]; then
  date +%-m >"${state_file}"
  date +%Y >>"${state_file}"
  exec rofi -show calendar \
    -modes "calendar:${script_path}" \
    -theme-str 'window { width: 17em; }' \
    -theme-str 'mainbox { children: [ message ]; padding: 1.2em; }' \
    -theme-str 'message { padding: 0; border: 0; }' \
    -theme-str 'textbox { horizontal-align: 0.5; }' \
    -kb-custom-1 "[43],h,[113]" \
    -kb-custom-2 "[46],l,[114]" \
    -kb-custom-3 "[19],0,[110]" \
    -kb-custom-4 "[44],j" \
    -kb-custom-5 "[45],k" \
    -kb-accept-entry "" \
    -kb-accept-custom "" \
    -kb-accept-alt "" \
    -me-accept-entry "" \
    -me-accept-custom ""
fi

month=$(sed -n '1p' "${state_file}" 2>/dev/null || true)
year=$(sed -n '2p' "${state_file}" 2>/dev/null || true)

if [[ -z "${month}" || -z "${year}" ]]; then
  month=$(date +%-m)
  year=$(date +%Y)
fi

case "${ROFI_RETV:-0}" in
  10)
    if (( month == 1 )); then
      month=12
      year=$((year - 1))
    else
      month=$((month - 1))
    fi
    ;;
  11)
    if (( month == 12 )); then
      month=1
      year=$((year + 1))
    else
      month=$((month + 1))
    fi
    ;;
  12)
    month=$(date +%-m)
    year=$(date +%Y)
    ;;
  13)
    year=$((year - 1))
    ;;
  14)
    year=$((year + 1))
    ;;
esac

printf '%s\n%s\n' "${month}" "${year}" >"${state_file}"

calendar=$(build_calendar "${month}" "${year}")
calendar=$(printf '%s\n' "${calendar}" | awk '{ printf "%s%s", (NR > 1 ? "&#10;" : ""), $0 }')

printf '\0use-hot-keys\x1ftrue\n'
printf '\0message\x1f%s\n' "${calendar}"
printf '.\0nonselectable\x1ftrue\n'
