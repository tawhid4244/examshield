#!/usr/bin/env bash
# =============================================================================
# server/submit.cgi - SPOOLING, step 1 (input side): receive one exam answer.
#
# Browser "Submit" -> nginx -> fcgiwrap -> this script (runs as www-data).
# It does only the FAST part, so many students can submit at the same moment:
#   1. note the exact arrival time (nanoseconds) - this is the OFFICIAL submit time
#   2. put the answer as one file into the spool folder /var/spool/examshield/incoming
#   3. tell the browser "received" with that time
# The SLOW part (saving into submissions.csv) is done later at a steady speed by
# spoold.sh. A slow server never changes a student's submit time.
# OS topic: SPOOLING (a buffer between fast producers and a slow consumer).
# =============================================================================
set -euo pipefail

# 1. Taken first, before anything else can delay us.
ARRIVAL="$(date +%s.%N)"

SUBMIT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
# shellcheck source=../common/lib.sh
source "$SUBMIT_DIR/../common/lib.sh"
MAX_BODY=65536

# cgi_reply <title> <text> : the HTTP answer (CGI: headers, empty line, page).
cgi_reply() {
  printf 'Content-Type: text/html\r\n\r\n'
  printf '<!DOCTYPE html><html><body style="font-family:sans-serif"><h2>%s</h2><p>%s</p><p><a href="/portal/">Back</a></p></body></html>\n' "$1" "$2"
}

submit_main() {
  local len="${CONTENT_LENGTH:-0}" ip="${REMOTE_ADDR:-}" name tmp
  if [[ "${REQUEST_METHOD:-}" != "POST" ]]; then
    cgi_reply "Please use the Submit button." ""
    return 0
  fi
  # Never trust the client: size must be a number between 1 and 64 KB.
  if ! [[ "$len" =~ ^[0-9]+$ ]] || (( len < 1 || len > MAX_BODY )); then
    cgi_reply "Answer is empty or too large." ""
    return 0
  fi
  valid_ipv4 "$ip" || ip="unknown"
  # 2. File name = arrival time + process id (unique, and sorts in arrival order).
  name="$ARRIVAL-$$.sub"
  tmp="$ES_SPOOL/incoming/.$name.tmp"
  { echo "$ip"; head -c "$len"; echo; } >"$tmp"
  # mv (rename) is atomic: the despooler never sees half a file.
  mv "$tmp" "$ES_SPOOL/incoming/$name"
  # 3.
  cgi_reply "Answer received." "Official submit time: $(date -d "@$ARRIVAL" '+%H:%M:%S.%3N')"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  submit_main
fi
