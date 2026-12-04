#!/usr/bin/env bash
# =============================================================================
# report/make_report.sh [session-id] - exam report (CSV files + one HTML page).
#
# Called by "examctl report". For the last (or given) exam session it collects:
#   attendance.csv   who logged in on which PC (from "last" / wtmp on each PC)
#   dns_blocked.csv  DNS lookups that were refused (server dnsmasq log)
#   fw_drops.csv     packets dropped by a firewall (lab PC + server kernel logs)
#   violations.csv   USB storage attempts and killed chat apps (agent logs)
#   summary.csv      one line per PC with all the counts
#   report.html      the same data as a clean static web page
# Output: /var/lib/examshield/reports/<date>_<lab>_<id>/
# and a copy at http://<server>/examshield/report/latest/
# CSV = plain text; it can be opened in Excel or imported into MySQL if needed.
# =============================================================================
set -euo pipefail

REPORT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
# shellcheck source=../common/lib.sh
source "$REPORT_DIR/../common/lib.sh"

# ---- small helpers -------------------------------------------------------------
# section <file> <NAME> : lines between "### NAME" and the next "### ..." line.
section() {
  awk -v n="### $2" '/^### / { p = ($0 == n); next } p' "$1" 2>/dev/null || true
}

# kfield <line> <KEY> : value of KEY=value inside a kernel log line.
kfield() {
  grep -oE "(^| )$2=[^ ]*" <<<"$1" | head -1 | sed "s/^ *$2=//" || true
}

to_epoch() {
  date -d "$1" +%s 2>/dev/null || echo 0
}

# in_window <epoch> : true if inside the exam session (START..END).
in_window() {
  (( $1 >= R_START && $1 <= R_END ))
}

csv_clean() {
  local v="${1//,/;}"
  printf '%s' "${v//$'\r'/}"
}

html_escape() {
  local s="$1"
  # Replacements are quoted: in Bash 5.2 an unquoted "&" means "the matched text".
  s="${s//&/"&amp;"}"
  s="${s//</"&lt;"}"
  s="${s//>/"&gt;"}"
  s="${s//\"/"&quot;"}"
  printf '%s' "$s"
}

# ---- parsers (pure functions: tested with fixture files) -------------------------
# parse_attendance <pc> <raw-file> : "last -R --time-format iso" lines -> CSV rows
parse_attendance() {
  local pc="$1" file="$2" user tty login f4 f5 rest logout le lo
  while read -r user tty login f4 f5 rest; do
    [[ "$login" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]] || continue
    if [[ "$f4" == "-" ]]; then
      logout="$f5"
    elif [[ "$f4" == "still" ]]; then
      logout="still logged in"
    else
      logout="$f4"
    fi
    le="$(to_epoch "$login")"
    if [[ "$logout" =~ ^[0-9]{4}- ]]; then lo="$(to_epoch "$logout")"; else lo="$R_END"; fi
    # Keep logins that overlap the exam time.
    if (( le <= R_END && lo >= R_START )); then
      printf '%s,%s,%s,%s,%s\n' "$pc" "$(csv_clean "$user")" "$(csv_clean "$tty")" "$login" "$logout"
    fi
  done < <(section "$file" ATTENDANCE)
}

# parse_violations <raw-file> : agent violation lines inside the exam time.
parse_violations() {
  local line t
  while read -r line; do
    [[ "$line" == *,*,*,*,* ]] || continue
    t="$(to_epoch "${line%%,*}")"
    in_window "$t" && printf '%s\n' "$line"
  done < <(section "$1" VIOLATIONS)
  return 0
}

# parse_fw_drops <pc-or-auto> <source> <file> : kernel log lines -> CSV rows
#   time,pc,source,proto,destination,port
parse_fw_drops() {
  local pc="$1" src="$2" file="$3" line t who
  while read -r line; do
    [[ "$line" == *EXAMSHIELD-* ]] || continue
    t="${line%% *}"
    who="$pc"
    if [[ "$pc" == "auto" ]]; then who="$(ip_to_pc "$(kfield "$line" SRC)")"; fi
    printf '%s,%s,%s,%s,%s,%s\n' "$t" "$who" "$src" "$(kfield "$line" PROTO)" \
      "$(kfield "$line" DST)" "$(kfield "$line" DPT)"
  done <"$file"
}

# parse_dns_blocked <dnsmasq-log-part> : "query[A] name from ip" for names NOT allowed.
parse_dns_blocked() {
  local mon day time rest type name ip
  local -a allowed=()
  mapfile -t allowed < <(tr ',' '\n' <<<"$R_ALLOWED" | awk 'NF')
  allowed+=("$DOMAIN")
  while read -r mon day time rest; do
    [[ "$rest" =~ query\[([A-Z]+)\]\ ([^ ]+)\ from\ ([0-9.]+) ]] || continue
    type="${BASH_REMATCH[1]}"
    name="${BASH_REMATCH[2],,}"
    ip="${BASH_REMATCH[3]}"
    [[ "$type" == "PTR" ]] && continue
    domain_is_allowed "$name" "${allowed[@]}" && continue
    printf '%s %s %s,%s,%s,%s,%s\n' "$mon" "$day" "$time" "$(ip_to_pc "$ip")" "$ip" "$type" "$(csv_clean "$name")"
  done <"$1"
}

# ip_to_pc <ip> : PC name from the session's PC list (or the IP itself).
ip_to_pc() {
  local name ip
  while read -r name ip _; do
    if [[ "$ip" == "$1" ]]; then echo "$name"; return 0; fi
  done <<<"$R_PCS"
  echo "$1"
}

# count_rows <file> <column> <value> : rows (without header) whose column = value
count_rows() {
  awk -F, -v c="$2" -v v="$3" 'NR > 1 && $c == v { n++ } END { print n + 0 }' "$1"
}

# csv_to_html <file> <title> : one <h2> + <table> (or "None.")
csv_to_html() {
  local file="$1" title="$2" first=1 line cell tag
  local -a cells
  printf '<h2>%s</h2>\n' "$(html_escape "$title")"
  if (( $(wc -l <"$file") <= 1 )); then
    echo "<p class=\"none\">None.</p>"
    return 0
  fi
  echo "<table>"
  while IFS= read -r line; do
    IFS=',' read -r -a cells <<<"$line"
    tag="td"
    (( first == 1 )) && tag="th"
    printf '<tr>'
    for cell in "${cells[@]}"; do
      printf '<%s>%s</%s>' "$tag" "$(html_escape "$cell")" "$tag"
    done
    printf '</tr>\n'
    first=0
  done <"$file"
  echo "</table>"
}

# ---- build the report from raw files (no network: unit-tested) -----------------------
# build_report <out-dir> : needs R_* variables and <out-dir>/raw/
build_report() {
  local out="$1" raw="$1/raw" name ip f collected tpl meta sections
  echo "pc,user,tty,login,logout" >"$out/attendance.csv"
  echo "time,pc,type,user,detail" >"$out/violations.csv"
  echo "time,pc,source,proto,destination,port" >"$out/fw_drops.csv"
  echo "time,pc,ip,type,domain" >"$out/dns_blocked.csv"
  while read -r name ip _; do
    [[ -n "$name" ]] || continue
    f="$raw/$name.out"
    [[ -f "$f" ]] || continue
    parse_attendance "$name" "$f" >>"$out/attendance.csv"
    parse_violations "$f" >>"$out/violations.csv"
    section "$f" FWDROPS >"$raw/$name.fw"
    parse_fw_drops "$name" "lab-pc" "$raw/$name.fw" >>"$out/fw_drops.csv"
  done <<<"$R_PCS"
  if [[ -f "$raw/gateway.log" ]]; then
    parse_fw_drops auto "gateway" "$raw/gateway.log" >>"$out/fw_drops.csv"
  fi
  if [[ -f "$raw/dnsmasq.log" ]]; then
    parse_dns_blocked "$raw/dnsmasq.log" >>"$out/dns_blocked.csv"
  fi
  # Summary: one row per PC.
  echo "pc,ip,data,logins,dns_blocked,fw_drops,usb_attempts,apps_killed" >"$out/summary.csv"
  while read -r name ip _; do
    [[ -n "$name" ]] || continue
    collected="collected"
    [[ -s "$raw/$name.out" && "$(cat "$raw/$name.rc" 2>/dev/null || echo 0)" == "0" ]] || collected="UNREACHABLE"
    printf '%s,%s,%s,%s,%s,%s,%s,%s\n' "$name" "$ip" "$collected" \
      "$(count_rows "$out/attendance.csv" 1 "$name")" \
      "$(count_rows "$out/dns_blocked.csv" 2 "$name")" \
      "$(count_rows "$out/fw_drops.csv" 2 "$name")" \
      "$(awk -F, -v p="$name" '$2 == p && $3 == "USB_STORAGE" { n++ } END { print n + 0 }' "$out/violations.csv")" \
      "$(awk -F, -v p="$name" '$2 == p && $3 == "APP_KILLED" { n++ } END { print n + 0 }' "$out/violations.csv")" \
      >>"$out/summary.csv"
  done <<<"$R_PCS"
  # HTML page from the template.
  meta="Lab $(html_escape "$R_LAB") &middot; Session $(html_escape "$R_ID") &middot; $(date -d "@$R_START" '+%Y-%m-%d %H:%M') to $(date -d "@$R_END" '+%H:%M') &middot; Allowed: $(html_escape "${R_ALLOWED:-none}")"
  sections="$(csv_to_html "$out/summary.csv" "Summary per PC")
$(csv_to_html "$out/attendance.csv" "Attendance (student logins)")
$(csv_to_html "$out/violations.csv" "Violations (USB storage, chat apps)")
$(csv_to_html "$out/dns_blocked.csv" "Blocked DNS lookups")
$(csv_to_html "$out/fw_drops.csv" "Firewall drops")"
  tpl="$(cat "$REPORT_DIR/template.html")"
  # Quoted replacements: characters like & stay literal.
  tpl="${tpl//@TITLE@/"ExamShield report - lab $(html_escape "$R_LAB")"}"
  tpl="${tpl//@META@/"$meta"}"
  tpl="${tpl//@SECTIONS@/"$sections"}"
  tpl="${tpl//@VERSION@/"$ES_VERSION"}"
  printf '%s\n' "$tpl" >"$out/report.html"
}

# ---- main: collect over SSH, then build ---------------------------------------------
job_collect() { pc_ssh "$2" collect --since "$R_START" --until "$R_END"; }

main() {
  local id="${1:-}" sdir out raw dns_start dns_end
  if [[ "$id" == "-h" || "$id" == "--help" ]]; then
    echo "Usage: examctl report [session-id]   (default: the last session)"
    return 0
  fi
  load_config
  [[ -n "$id" ]] || id="$(cat "$ES_VAR/current_session" 2>/dev/null || true)"
  valid_session_id "$id" || die "No session found (or bad id '$id'). Sessions: $(ls "$ES_VAR/sessions" 2>/dev/null | paste -sd' ' -)"
  sdir="$ES_VAR/sessions/$id"
  [[ -f "$sdir/session.env" ]] || die "Session $id not found."
  # shellcheck source=/dev/null
  source "$sdir/session.env"
  R_ID="$S_ID"; R_LAB="$S_LAB"; R_START="$S_START"; R_END="${S_END:-$(date +%s)}"
  R_ALLOWED="$S_ALLOWED"
  R_PCS="$(pcs_read "$sdir/pcs.list")"
  out="$ES_VAR/reports/$(date -d "@$R_START" +%Y-%m-%d)_${R_LAB}_${R_ID}"
  raw="$out/raw"
  mkdir -p "$raw"
  echo "Collecting logs from lab PCs ..."
  local -a pcs=()
  if [[ -n "$R_PCS" ]]; then
    mapfile -t pcs <<<"$R_PCS"
  fi
  parallel_run job_collect "$raw" "${pcs[@]}"
  # Server logs for the exam time only.
  dns_start="${S_DNS_START:-0}"
  dns_end="${S_DNS_END:-$(wc -l <"$DNS_LOG" 2>/dev/null || echo 0)}"
  if [[ -f "$DNS_LOG" ]]; then
    sed -n "$(( dns_start + 1 )),${dns_end}p" "$DNS_LOG" >"$raw/dnsmasq.log"
  fi
  journalctl -k --since "@$R_START" --until "@$R_END" -o short-iso --no-pager 2>/dev/null \
    | grep 'EXAMSHIELD-DROP' >"$raw/gateway.log" || true
  build_report "$out"
  # Publish the latest report on the server's web page.
  run_cmd mkdir -p "$ES_WWW/examshield/report/latest"
  run_cmd cp "$out"/*.csv "$out/report.html" "$ES_WWW/examshield/report/latest/"
  echo "Report: $out/report.html"
  echo "Web:    http://$SERVER_IP/examshield/report/latest/report.html"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
