#!/usr/bin/env bash
# =============================================================================
# server/watch.sh - LIVE ALERTS for the teacher during the exam ("examctl watch").
#
# In exam mode every DNS lookup of every lab PC goes to this server (dnsmasq,
# option log-queries). We follow that log file live (tail -F) and print an alert
# the moment a lab PC asks for a website that is NOT allowed:
#     [ALERT] 10:31:05  pc-03 (192.168.0.107) tried: chat.openai.com
# Every alert is also saved in /var/log/examshield/alerts.log.
# Browsers retry many times, so the same PC + site is shown once per 30 s.
# Stop with Ctrl+C (the SIGINT signal ends tail and this script).
#
# OS topics: a log file read as a stream, a pipe between two processes,
# a long-running process, signals.
# =============================================================================
set -euo pipefail

WATCH_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
# The report already knows how to read a dnsmasq line (parse_dns_blocked, ip_to_pc).
# shellcheck source=../report/make_report.sh
source "$WATCH_DIR/../report/make_report.sh"

ALERT_REPEAT=30
declare -A LAST_ALERT=()

# watch_line <dnsmasq-log-line> : print + save an alert if the line is a blocked lookup.
watch_line() {
  local csv time pc ip type name key now
  # The allowed list can change during the exam (examctl allow): read it every time.
  R_ALLOWED="$(grep -vE '^[[:space:]]*(#|$)' "$ES_ALLOWED" 2>/dev/null | paste -sd, - || true)"
  csv="$(parse_dns_blocked <(printf '%s\n' "$1"))"
  [[ -n "$csv" ]] || return 0
  IFS=, read -r time pc ip type name <<<"$csv"
  # Same PC + same site again within 30 s: do not repeat the alert.
  key="$pc $name"
  now="$(date +%s)"
  if (( now - ${LAST_ALERT[$key]:-0} < ALERT_REPEAT )); then
    return 0
  fi
  LAST_ALERT[$key]="$now"
  # \a = terminal bell, so the teacher also hears it.
  printf '\a%s[ALERT]%s %s  %s (%s) tried: %s\n' "$C_RED" "$C_RESET" "${time##* }" "$pc" "$ip" "$name"
  echo "$(date '+%F %T'),$pc,$ip,$type,$name" >>"$ES_LOG/alerts.log"
}

watch_main() {
  local line
  load_config
  R_PCS="$(pcs_read)"
  [[ -f "$DNS_LOG" ]] || die "No DNS log yet ($DNS_LOG). Is the server installed?"
  if [[ "$(get_state)" != "exam" ]]; then
    warn "No exam is running now. Alerts start when you run: examctl start"
  fi
  echo "${C_BOLD}Live alerts${C_RESET}: every blocked website a lab PC tries. Ctrl+C to stop."
  # -n0 = only NEW lines, -F = keep following even if the log file is rotated.
  tail -n0 -F "$DNS_LOG" 2>/dev/null | while IFS= read -r line; do
    watch_line "$line"
  done
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  watch_main "$@"
fi
