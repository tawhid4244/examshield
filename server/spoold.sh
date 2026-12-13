#!/usr/bin/env bash
# =============================================================================
# server/spoold.sh - SPOOLING, step 2 (output side): the despooler.
#
# submit.cgi drops every exam answer as a file into /var/spool/examshield/incoming
# (fast, any number at the same moment). This service takes them out at a STEADY
# speed - at most SPOOL_RATE answers per second, oldest first - and adds one line
# per answer to /var/lib/examshield/submissions.csv:
#   arrival_time, pc, ip, answers, saved_time, waited_ms
# arrival_time is the time the answer ENTERED the spool (official submit time);
# saved_time shows how long it waited in the buffer. So when 50 students submit at
# once, everyone keeps their exact time, even if saving takes a few seconds.
#
# Usage: spoold.sh loop     (systemd service examshield-spoold, runs forever)
#        spoold.sh once     (one batch, for testing)
# OS topics: spooling, producer/consumer, FCFS queue, a daemon (systemd service).
# =============================================================================
set -euo pipefail

SPOOLD_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
# shellcheck source=../common/lib.sh
source "$SPOOLD_DIR/../common/lib.sh"

# spool_pc_of <ip> : PC name from pcs.list (or the IP itself)
spool_pc_of() {
  local name
  name="$(pcs_read | awk -v ip="$1" '$2 == ip { print $1; exit }')"
  echo "${name:-$1}"
}

# spool_batch : save up to SPOOL_RATE waiting answers, in arrival order (FCFS).
spool_batch() {
  local f base arrival ip answers saved waited
  mkdir -p "$ES_SPOOL/done" "$(dirname "$SUBMIT_CSV")"
  if [[ ! -f "$SUBMIT_CSV" ]]; then
    echo "arrival_time,pc,ip,answers,saved_time,waited_ms" >"$SUBMIT_CSV"
  fi
  # File names start with the arrival time, so "sort" = oldest first.
  while read -r f; do
    [[ -n "$f" ]] || continue
    base="$(basename "$f" .sub)"
    arrival="${base%-*}"
    { read -r ip; read -r answers || true; } <"$f"
    # Keep only safe characters (no commas/newlines = the CSV cannot break).
    answers="$(printf '%s' "$answers" | tr -c 'A-Za-z0-9=&_.@+-' '_' | cut -c1-300)"
    saved="$(date +%s.%N)"
    waited="$(awk -v a="$arrival" -v s="$saved" 'BEGIN { printf "%d", (s - a) * 1000 }')"
    printf '%s,%s,%s,%s,%s,%s\n' "$(date -d "@$arrival" '+%F %T.%3N')" "$(spool_pc_of "$ip")" \
      "$ip" "$answers" "$(date -d "@$saved" '+%T.%3N')" "$waited" >>"$SUBMIT_CSV"
    mv "$f" "$ES_SPOOL/done/"
  done < <(find "$ES_SPOOL/incoming" -maxdepth 1 -name '*.sub' 2>/dev/null | sort | head -n "$SPOOL_RATE")
}

spoold_main() {
  load_config
  case "${1:-}" in
    once) spool_batch ;;
    loop)
      while true; do
        spool_batch
        sleep 1
      done ;;
    *) sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  spoold_main "$@"
fi
