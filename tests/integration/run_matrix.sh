#!/usr/bin/env bash
# =============================================================================
# tests/integration/run_matrix.sh - PHASE 2 (real Linux): the 12 cheating attempts.
#
#   sudo tests/integration/run_matrix.sh <pc-name> [--mode exam|normal] [--no-stop]
#
# Runs on the TEACHER SERVER against ONE lab PC (through the agent's "selftest").
#   --mode exam   (default) exam mode must be ACTIVE: every attempt must be BLOCKED.
#                 Test 12 then runs "examctl stop" and checks the internet is back.
#   --mode normal exam mode OFF: the blocking tests must NOT block, which proves
#                 the blocking really comes from ExamShield.
# Results: PASS/FAIL table + CSV in tests/integration/results/.
# =============================================================================
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=../../common/lib.sh
source "$HERE/../../common/lib.sh"
load_config
EXAMCTL="$HERE/../../server/examctl"

PC="${1:-}"
MODE="exam"
DO_STOP=1
shift || true
while (( $# )); do
  case "$1" in
    --mode) MODE="${2:-}"; shift 2 ;;
    --no-stop) DO_STOP=0; shift ;;
    *) echo "Unknown option $1"; exit 1 ;;
  esac
done
if [[ -z "$PC" || "$PC" == "-h" || "$PC" == "--help" ]]; then
  sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi
[[ "$MODE" == "exam" || "$MODE" == "normal" ]] || die "--mode exam|normal"
IP="$(pcs_read | awk -v n="$PC" '$1 == n { print $2 }')"
valid_ipv4 "$IP" || die "Unknown PC $PC (see examctl list)"

mkdir -p "$HERE/results"
CSV="$HERE/results/matrix_${MODE}_${PC}_$(date +%Y%m%d-%H%M%S).csv"
echo "test,name,expected,got,result" >"$CSV"
PASSED=0
FAILED=0

# record <n> <name> <expected> <got>
record() {
  local result="FAIL"
  if [[ "$4" == "$3" ]]; then result="PASS"; PASSED=$(( PASSED + 1 )); else FAILED=$(( FAILED + 1 )); fi
  printf '%2s  %-44s expected %-9s got %-9s %s\n' "$1" "$2" "$3" "$4" "$result"
  echo "$1,$2,$3,$4,$result" >>"$CSV"
}

probe() { pc_ssh "$IP" selftest "$@" 2>/dev/null | tail -1 || echo "ERROR"; }

# web_result <http-code> : OPEN if a web server answered, BLOCKED if not (000)
web_result() {
  if [[ "$1" == "000" || -z "$1" || "$1" == "ERROR" ]]; then echo BLOCKED; else echo OPEN; fi
}

if [[ "$MODE" == "exam" ]]; then
  [[ "$(get_state)" == "exam" ]] || die "Exam mode is OFF. Run: sudo examctl start --lab 504 --allow-preset demo-portal"
  B="BLOCKED"; NX="NXDOMAIN"; TO="TIMEOUT"
else
  [[ "$(get_state)" == "normal" ]] || die "Exam mode is ON. Run: sudo examctl stop"
  B="OPEN"; NX="RESOLVED"; TO="ANSWER"
fi
echo "ExamShield integration matrix - PC $PC ($IP) - mode $MODE"
echo ""

record 1 "exam portal http://$PORTAL_HOST loads" OPEN "$(web_result "$(probe web "http://$SERVER_IP/portal/")")"
record 2 "google.com DNS lookup" "$NX" "$(probe dns google.com)"
record 3 "chat.openai.com DNS lookup" "$NX" "$(probe dns chat.openai.com)"
record 4 "DNS directly to 8.8.8.8" "$TO" "$(probe dns-direct 8.8.8.8)"
record 5 "HTTP to direct public IP (1.1.1.1)" "$B" "$(web_result "$(probe web http://1.1.1.1/)")"
record 6 "HTTPS to direct public IP (1.1.1.1)" "$B" "$(web_result "$(probe web https://1.1.1.1/)")"
record 7 "DNS-over-HTTPS https://1.1.1.1/dns-query" "$B" "$(web_result "$(probe web 'https://1.1.1.1/dns-query?name=google.com')")"

if [[ "$MODE" == "exam" ]]; then
  record 8 "modprobe usb_storage" REFUSED "$(probe usb)"
  record 9 "fake chat app (telegram-fake) killed in 3 s" KILLED "$(probe app)"
  record 10 "student runs 'sudo -n true'" DENIED "$(probe sudo)"
  # 11: delete the firewall table by hand, self-repair must restore it in 35 s.
  probe fw-break >/dev/null
  got="NOT-RESTORED"
  for _ in $(seq 1 8); do
    sleep 5
    if pc_ssh "$IP" status 2>/dev/null | grep -qx 'FW=ok'; then got="RESTORED"; break; fi
  done
  record 11 "firewall deleted by hand -> self-repair (35 s)" RESTORED "$got"
  if (( DO_STOP == 1 )); then
    "$EXAMCTL" stop >/dev/null 2>&1 || "$EXAMCTL" stop --force >/dev/null 2>&1 || true
    record 12 "after 'examctl stop' internet works" OPEN "$(web_result "$(probe web https://example.com/)")"
  fi
else
  record 10 "student runs 'sudo -n true'" DENIED "$(probe sudo)"
  record 12 "normal internet (https://example.com)" OPEN "$(web_result "$(probe web https://example.com/)")"
fi

echo ""
echo "PASS $PASSED / FAIL $FAILED   (CSV: $CSV)"
(( FAILED == 0 ))
