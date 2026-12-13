#!/usr/bin/env bash
# =============================================================================
# common/lib.sh - shared helpers used by EVERY ExamShield script.
#
#   1. paths + config loading          (one config file: examshield.conf)
#   2. colours and messages
#   3. run_cmd / write_file            (the ONE door for system changes -> dry-run)
#   4. input validation                (IPs, domains, names, codes, URLs)
#   5. allowed websites + presets
#   6. lab PC list (pcs.list)
#   7. SSH wrapper + parallel engine   (used by examctl)
#   8. CPU scheduling of the per-PC jobs (FCFS / SJF)
#
# This file is "sourced" (included) by other scripts. It is never run alone.
# =============================================================================

# ---- 1. Paths -----------------------------------------------------------------
# ES_HOME = the folder that holds common/, server/, client/ (repo or install dir).
ES_HOME="${ES_HOME:-$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)}"
# ES_ROOT is empty on a real machine. Unit tests set it to a temp folder, so the
# tests never touch the real /etc or /var.
ES_ROOT="${ES_ROOT:-}"
ES_ETC="${ES_ETC:-$ES_ROOT/etc/examshield}"
ES_VAR="${ES_VAR:-$ES_ROOT/var/lib/examshield}"
ES_LOG="${ES_LOG:-$ES_ROOT/var/log/examshield}"
ES_WWW="${ES_WWW:-$ES_ROOT/var/www/examshield}"
ES_CONF="${ES_CONF:-$ES_ETC/examshield.conf}"
ES_PCS="${ES_PCS:-$ES_ETC/pcs.list}"
ES_ALLOWED="${ES_ALLOWED:-$ES_ETC/allowed.list}"
ES_STATE_FILE="${ES_STATE_FILE:-$ES_ETC/state}"
# Spool folder for exam answers (submit.cgi puts them in, spoold.sh takes them out).
ES_SPOOL="${ES_SPOOL:-$ES_ROOT/var/spool/examshield}"
ES_VERSION="$(tr -d '\r\n' <"$ES_HOME/VERSION" 2>/dev/null || echo 0.0.0)"
# Path of the agent ON THE LAB PC (used by ssh and by the sudoers rule).
ES_AGENT_PATH="/usr/local/sbin/examshield-agent"

# Unit tests put fake system commands (ssh, nft, systemctl ...) first in PATH.
if [[ -n "${EXAMSHIELD_MOCK_BIN:-}" ]]; then
  PATH="$EXAMSHIELD_MOCK_BIN:$PATH"
  export PATH
fi

# ---- 2. Colours and messages --------------------------------------------------
# Colours only when writing to a real terminal (tests and logs stay plain).
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BOLD=$'\033[1m'; C_RESET=$'\033[0m'
else
  C_RED=""; C_GREEN=""; C_YELLOW=""; C_BOLD=""; C_RESET=""
fi

info() { printf '%s\n' "$*"; }
warn() { printf '%sWARNING:%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
err()  { printf '%sERROR:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
die()  { err "$*"; exit 1; }

# Print a word in green (OK) or red (FAIL), without a newline.
green() { printf '%s%s%s' "$C_GREEN" "$*" "$C_RESET"; }
red()   { printf '%s%s%s' "$C_RED" "$*" "$C_RESET"; }

is_dryrun() { [[ "${EXAMSHIELD_DRYRUN:-0}" == "1" ]]; }

# Append one time-stamped line to a log file. Logging never stops the script.
log_to() {
  local file="$1"
  shift
  is_dryrun && return 0
  mkdir -p "$(dirname "$file")" 2>/dev/null || true
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$file" 2>/dev/null || true
}

# ---- 3. The ONE door for system changes ---------------------------------------
# run_cmd <command> [args...]
#   Normal:            runs the command.
#   EXAMSHIELD_DRYRUN=1: only prints what it WOULD run (safe on any computer).
run_cmd() {
  if is_dryrun; then
    printf '[dry-run] %s\n' "$*"
    return 0
  fi
  "$@"
}

# write_file <path> <mode>  -- save standard input into <path> with permissions <mode>.
# The file is written to a temp name first and then renamed (never half-written).
write_file() {
  local path="$1" mode="$2" tmp
  if is_dryrun; then
    printf '[dry-run] write %s (mode %s)\n' "$path" "$mode"
    cat >/dev/null
    return 0
  fi
  mkdir -p "$(dirname "$path")"
  tmp="$(mktemp "$path.XXXXXX")"
  cat >"$tmp"
  chmod "$mode" "$tmp"
  mv -f "$tmp" "$path"
}

# need_root: stop with a clear message if we are not root.
need_root() {
  if is_dryrun || [[ -n "$ES_ROOT" ]]; then
    return 0
  fi
  [[ "$(id -u)" == "0" ]] || die "Please run as root: sudo $(basename "$0") $*"
}

# ---- 1b. Config ------------------------------------------------------------------
# Default values. examshield.conf only needs to contain what is different.
config_defaults() {
  ROLE=""
  NET_MODE="central"          # central | lan
  WAN_NIC=""                  # central mode: network card to the internet
  LAB_NIC=""                  # central mode: network card to the lab switch
  SERVER_IP="10.10.10.1"      # server address seen by the lab PCs
  LAB_SUBNET="10.10.10.0/24"
  DHCP_START="10.10.10.100"
  DHCP_END="10.10.10.150"
  DHCP_LEASE="12h"
  DOMAIN="exam.lan"
  PORTAL_HOST="portal.exam.lan"
  UPSTREAM_DNS=""             # empty = use the server's normal DNS servers
  APP_BLACKLIST="telegram discord whatsapp signal skype slack zoom teams viber element anydesk teamviewer"
  STUDENT_USER="student"
  STUDENT_PASSWORD="student"  # only used when the installer CREATES the student user
  LOCAL_ADMINS=""             # lab PC admins who may keep sudo (space separated)
  ADMIN_USER="examadmin"      # remote admin user the server uses over SSH
  LAB_NAME="lab"
  PC_NAME=""                  # lab PC only: its name (default = hostname)
  PAIR_CODE=""
  MAX_PARALLEL=10
  SSH_TIMEOUT=5
  SCHED_POLICY="sjf"          # order of per-PC jobs: sjf (Shortest Job First) | fcfs
  BURST_FILE="$ES_VAR/burst-times.txt"
  SSH_KEY="$ES_ETC/ssh/id_ed25519"
  SERVER_LOG="$ES_LOG/server.log"
  AGENT_LOG="$ES_LOG/agent.log"
  VIOLATION_LOG="$ES_LOG/violations.csv"
  DNS_LOG="$ES_LOG/dnsmasq.log"
  SUBMIT_CSV="$ES_VAR/submissions.csv"
  SPOOL_RATE=5               # answers saved per second by the despooler (steady output speed)
}

# load_config: defaults first, then the values from examshield.conf.
load_config() {
  config_defaults
  if [[ -r "$ES_CONF" ]]; then
    # shellcheck source=/dev/null
    source "$ES_CONF"
  fi
  [[ "$MAX_PARALLEL" =~ ^[0-9]+$ && "$MAX_PARALLEL" -ge 1 ]] || MAX_PARALLEL=10
  [[ "$SSH_TIMEOUT" =~ ^[0-9]+$ && "$SSH_TIMEOUT" -ge 1 ]] || SSH_TIMEOUT=5
  [[ "$SCHED_POLICY" == "fcfs" || "$SCHED_POLICY" == "sjf" ]] || SCHED_POLICY="sjf"
}

# set_config_value KEY VALUE : change (or add) one line KEY="VALUE" in examshield.conf.
set_config_value() {
  local key="$1" value="$2" tmp
  [[ "$key" =~ ^[A-Z_][A-Z0-9_]*$ ]] || die "bad config key: $key"
  # Refuse characters that could break out of the quotes.
  if [[ "$value" == *[\"\$\`\\]* || "$value" == *$'\n'* ]]; then
    die "bad characters in value for $key"
  fi
  if is_dryrun; then
    printf '[dry-run] set %s="%s" in %s\n' "$key" "$value" "$ES_CONF"
    return 0
  fi
  mkdir -p "$(dirname "$ES_CONF")"
  touch "$ES_CONF"
  tmp="$(mktemp "$ES_CONF.XXXXXX")"
  awk -v k="$key" -v v="$value" '
    BEGIN { done = 0 }
    index($0, k "=") == 1 { print k "=\"" v "\""; done = 1; next }
    { print }
    END { if (!done) print k "=\"" v "\"" }
  ' "$ES_CONF" >"$tmp"
  chmod 600 "$tmp"
  mv -f "$tmp" "$ES_CONF"
}

# State: "exam" or "normal" (file $ES_ETC/state).
get_state() {
  local s=""
  s="$(cat "$ES_STATE_FILE" 2>/dev/null || true)"
  if [[ "$s" == "exam" ]]; then echo exam; else echo normal; fi
}
set_state() {
  printf '%s\n' "$1" | write_file "$ES_STATE_FILE" 644
}

# ---- 4. Input validation ----------------------------------------------------------
valid_ipv4() {
  local ip="$1" part
  local -a parts
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  IFS=. read -r -a parts <<<"$ip"
  for part in "${parts[@]}"; do
    (( 10#$part <= 255 )) || return 1
  done
}

valid_domain() {
  local d="$1"
  (( ${#d} <= 253 )) || return 1
  [[ "$d" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]]
}

valid_pc_name()    { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$ ]]; }
valid_lab()        { [[ "$1" =~ ^[A-Za-z0-9_-]{1,20}$ ]]; }
valid_pair_code()  { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}$ ]]; }
valid_session_id() { [[ "$1" =~ ^[0-9]{8}-[0-9]{6}$ ]]; }
valid_nic()        { [[ "$1" =~ ^[A-Za-z0-9._-]{1,15}$ ]]; }
valid_epoch()      { [[ "$1" =~ ^[0-9]{1,12}$ ]]; }

# valid_url: http(s)://host[/path] with a valid host and no shell special characters.
valid_url() {
  local url="$1" host
  [[ "$url" =~ ^https?://[A-Za-z0-9._~:/?#@%=+-]+$ ]] || return 1
  host="$(normalize_site "$url")"
  valid_domain "$host" || valid_ipv4 "$host"
}

# normalize_site "HTTPS://Exam.Example.com:443/x" -> "exam.example.com"
normalize_site() {
  local s="${1,,}"
  s="${s#http://}"
  s="${s#https://}"
  s="${s%%/*}"
  s="${s%%:*}"
  s="${s%.}"
  printf '%s\n' "$s"
}

# ---- 5. Allowed websites ----------------------------------------------------------
# parse_sites "a.com,b.com" "1.2.3.4" ... -> prints one clean entry per line.
# Returns 1 (and prints an error) if any entry is not a domain or IPv4 address.
parse_sites() {
  local raw item site
  local -a items
  for raw in "$@"; do
    IFS=', ' read -r -a items <<<"$raw"
    for item in "${items[@]}"; do
      [[ -z "$item" ]] && continue
      site="$(normalize_site "$item")"
      if valid_ipv4 "$site" || valid_domain "$site"; then
        printf '%s\n' "$site"
      else
        err "Not a valid domain or IPv4 address: '$item'"
        return 1
      fi
    done
  done
}

# preset_entries <name> : print the sites listed in config/presets/<name>.list
preset_entries() {
  local name="$1" file line
  [[ "$name" =~ ^[a-z0-9-]+$ ]] || { err "Bad preset name: $name"; return 1; }
  file="$ES_HOME/config/presets/$name.list"
  [[ -f "$file" ]] || { err "Unknown preset: $name (see $ES_HOME/config/presets/)"; return 1; }
  while read -r line; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [[ -z "$line" ]] && continue
    parse_sites "$line" || return 1
  done <"$file"
}

list_presets() {
  local f
  for f in "$ES_HOME"/config/presets/*.list; do
    basename "$f" .list
  done
}

# domain_is_allowed <domain> <allowed...> : true if equal to, or a subdomain of, an entry.
domain_is_allowed() {
  local d="$1" a
  shift
  for a in "$@"; do
    if [[ "$d" == "$a" || "$d" == *".$a" ]]; then
      return 0
    fi
  done
  return 1
}

# join_by <separator> <items...>
join_by() {
  local sep="$1" out="" item
  shift
  for item in "$@"; do
    if [[ -z "$out" ]]; then out="$item"; else out="$out$sep$item"; fi
  done
  printf '%s' "$out"
}

# ---- 6. Lab PC list (pcs.list: "name ip [mac]") -------------------------------------
# pcs_read [file] : print "name ip mac" for every valid line, sorted by name.
pcs_read() {
  local file="${1:-$ES_PCS}" name ip mac rest
  [[ -f "$file" ]] || return 0
  while read -r name ip mac rest; do
    [[ -z "$name" || "$name" == \#* ]] && continue
    if valid_pc_name "$name" && valid_ipv4 "$ip"; then
      printf '%s %s %s\n' "$name" "$ip" "${mac:--}"
    else
      warn "pcs.list: ignoring bad line: $name $ip"
    fi
  done < <(tr -d '\r' <"$file") | sort -V
}

# pcs_select [only-csv] : all PCs, or only the ones named in "pc-03,pc-07".
pcs_select() {
  local only="${1:-}" name ip mac
  local -a wanted
  if [[ -z "$only" ]]; then
    pcs_read
    return 0
  fi
  IFS=', ' read -r -a wanted <<<"$only"
  for name in "${wanted[@]}"; do
    valid_pc_name "$name" || { err "Bad PC name: $name"; return 1; }
    grep -q "^$name " < <(pcs_read) || { err "Unknown PC: $name (see 'examctl list')"; return 1; }
  done
  while read -r name ip mac; do
    for w in "${wanted[@]}"; do
      if [[ "$name" == "$w" ]]; then
        printf '%s %s %s\n' "$name" "$ip" "$mac"
      fi
    done
  done < <(pcs_read)
  return 0
}

# pcs_add <name> <ip> [mac] : add a PC (replaces an old line with the same name or IP).
pcs_add() {
  local name="$1" ip="$2" mac="${3:--}" tmp
  valid_pc_name "$name" || { err "Bad PC name: $name"; return 1; }
  valid_ipv4 "$ip" || { err "Bad IP address: $ip"; return 1; }
  [[ "$mac" == "-" || "$mac" =~ ^[0-9a-fA-F:]{17}$ ]] || { err "Bad MAC address: $mac"; return 1; }
  if is_dryrun; then echo "[dry-run] add $name $ip $mac to $ES_PCS"; return 0; fi
  mkdir -p "$(dirname "$ES_PCS")"
  tmp="$(mktemp "$ES_PCS.XXXXXX")"
  pcs_read | awk -v n="$name" -v i="$ip" '$1 != n && $2 != i' >"$tmp"
  printf '%s %s %s\n' "$name" "$ip" "$mac" >>"$tmp"
  {
    echo "# ExamShield lab PC list: name ip mac   (edit with: examctl add / remove / discover)"
    sort -V "$tmp"
  } >"$tmp.2"
  rm -f "$tmp"
  chmod 644 "$tmp.2"
  mv -f "$tmp.2" "$ES_PCS"
}

# pcs_remove <name>
pcs_remove() {
  local name="$1" tmp
  valid_pc_name "$name" || { err "Bad PC name: $name"; return 1; }
  grep -q "^$name " < <(pcs_read) || { err "Unknown PC: $name"; return 1; }
  if is_dryrun; then echo "[dry-run] remove $name from $ES_PCS"; return 0; fi
  tmp="$(mktemp "$ES_PCS.XXXXXX")"
  {
    echo "# ExamShield lab PC list: name ip mac   (edit with: examctl add / remove / discover)"
    pcs_read | awk -v n="$name" '$1 != n'
  } >"$tmp"
  chmod 644 "$tmp"
  mv -f "$tmp" "$ES_PCS"
}

# ---- 7. SSH + parallel engine -----------------------------------------------------
# pc_ssh <ip> <agent arguments...>
#   Runs "sudo examshield-agent <arguments>" on a lab PC as user examadmin, with the
#   server's private key. BatchMode = never ask for a password. A dead PC gives up
#   after SSH_TIMEOUT seconds; "timeout" is a hard limit for a PC that hangs later.
pc_ssh() {
  local ip="$1"
  shift
  local -a cmd=(ssh -i "$SSH_KEY"
    -o BatchMode=yes
    -o ConnectTimeout="$SSH_TIMEOUT"
    -o StrictHostKeyChecking=accept-new
    -o UserKnownHostsFile="$ES_ETC/ssh/known_hosts"
    -o LogLevel=ERROR
    "$ADMIN_USER@$ip" sudo -n "$ES_AGENT_PATH" "$@")
  if command -v timeout >/dev/null 2>&1; then
    run_cmd timeout "$(( SSH_TIMEOUT * 8 ))" "${cmd[@]}"
  else
    run_cmd "${cmd[@]}"
  fi
}

# Exit codes that mean "could not reach the PC" (ssh error / hard timeout).
rc_unreachable() { [[ "$1" == "255" || "$1" == "124" ]]; }

# parallel_run <function> <result-dir> <"name ip mac" lines...>
#   Runs "<function> <name> <ip>" for every PC, at most MAX_PARALLEL at the same time.
#   Each PC's output goes to <result-dir>/<name>.out and its exit code to <name>.rc,
#   so one dead PC never blocks or breaks the others.
#   The ORDER in which PCs get a slot is chosen by the CPU-scheduling policy
#   SCHED_POLICY (fcfs or sjf, see sched_order). Each job's run time ("burst time")
#   is saved in <result-dir>/<name>.ms, so the next run can use it.
parallel_run() {
  local func="$1" outdir="$2" line name ip running=0 t0
  local -a queue=()
  shift 2
  mkdir -p "$outdir"
  if (( $# > 0 )); then
    mapfile -t queue < <(sched_order "$@")
  fi
  for line in "${queue[@]}"; do
    read -r name ip _ <<<"$line"
    [[ -n "$name" ]] || continue
    (
      t0="$(date +%s%N)"
      if "$func" "$name" "$ip" >"$outdir/$name.out" 2>&1; then
        echo 0 >"$outdir/$name.rc"
      else
        echo "$?" >"$outdir/$name.rc"
      fi
      # burst time of this job in milliseconds
      echo $(( ($(date +%s%N) - t0) / 1000000 )) >"$outdir/$name.ms"
      # dispatch log: in which order the jobs really started (used by tests)
      echo "$name" >>"$outdir/.order"
    ) &
    running=$(( running + 1 ))
    # Pool is full: wait until any one job finishes.
    if (( running >= MAX_PARALLEL )); then
      wait -n 2>/dev/null || true
      running=$(( running - 1 ))
    fi
  done
  wait || true
}

# ---- 8. CPU scheduling of the per-PC jobs (course topic: FCFS / SJF) --------------
# Every lab PC job is like a process; MAX_PARALLEL slots are like CPUs.
# Burst time = how long the job took last time (saved in BURST_FILE as "name ms").
#   fcfs : First Come First Served - jobs start in list order (sorted by name)
#   sjf  : Shortest Job First (non-preemptive) - shortest last burst first.
#          Fast PCs are locked first, so the AVERAGE waiting time is the lowest.
#          A PC with no history counts as 0 ms (it starts early, then gets measured).

# burst_of <name> : last measured burst time in ms (0 if unknown).
burst_of() {
  local ms=""
  if [[ -f "$BURST_FILE" ]]; then
    ms="$(awk -v n="$1" '$1 == n { print $2 }' "$BURST_FILE" | tail -1)"
  fi
  if [[ "$ms" =~ ^[0-9]+$ ]]; then echo "$ms"; else echo 0; fi
}

# sched_order <"name ip mac" lines...> : print the lines in scheduling order.
sched_order() {
  local line name
  if [[ "$SCHED_POLICY" != "sjf" ]]; then
    printf '%s\n' "$@"
    return 0
  fi
  # SJF: put the burst time in front, sort by it (stable: ties keep FCFS order), remove it.
  for line in "$@"; do
    read -r name _ <<<"$line"
    printf '%s\t%s\n' "$(burst_of "$name")" "$line"
  done | sort -s -n -k1,1 | cut -f2-
}

# burst_save <result-dir> <"name ip mac" lines...> : remember this run's burst times.
burst_save() {
  local outdir="$1" line name ms tmp
  shift
  is_dryrun && return 0
  # Timing data is only a hint: never let it stop a command (e.g. run without root).
  mkdir -p "$(dirname "$BURST_FILE")" 2>/dev/null || return 0
  [[ -w "$(dirname "$BURST_FILE")" ]] || return 0
  touch "$BURST_FILE"
  tmp="$(mktemp "$BURST_FILE.XXXXXX")"
  cp "$BURST_FILE" "$tmp"
  for line in "$@"; do
    read -r name _ <<<"$line"
    ms="$(cat "$outdir/$name.ms" 2>/dev/null || true)"
    [[ "$ms" =~ ^[0-9]+$ ]] || continue
    # drop the old value of this PC, then add the new one
    awk -v n="$name" '$1 != n' "$tmp" >"$tmp.2"
    printf '%s %s\n' "$name" "$ms" >>"$tmp.2"
    mv -f "$tmp.2" "$tmp"
  done
  chmod 644 "$tmp"
  mv -f "$tmp" "$BURST_FILE"
}

# pc_rc <result-dir> <name> : exit code saved by parallel_run (255 if missing).
pc_rc() {
  cat "$1/$2.rc" 2>/dev/null || echo 255
}

# kv <KEY> <file> : value of a "KEY=value" line (agent status output).
kv() {
  awk -F= -v k="$1" '$1 == k { print substr($0, length(k) + 2); exit }' "$2" 2>/dev/null || true
}

# Timing helpers (seconds with one decimal).
now_s() { date +%s.%N; }
elapsed_since() { awk -v a="$1" -v b="$(now_s)" 'BEGIN { printf "%.1f", b - a }'; }
