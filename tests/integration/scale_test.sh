#!/usr/bin/env bash
# =============================================================================
# tests/integration/scale_test.sh - PHASE 2 (real Linux): 25-PC scale test.
#
#   sudo tests/integration/scale_test.sh [fake-count]   (default 22)
#
# Adds fake PCs on unused IPs (10.10.10.201...) to pcs.list, then times
# "examctl check" and "examctl start". Both must finish in under ~30 s, the real
# PCs must be locked and the fakes UNREACHABLE. Then stop --force and clean up.
# =============================================================================
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=../../common/lib.sh
source "$HERE/../../common/lib.sh"
load_config
EXAMCTL="$HERE/../../server/examctl"
COUNT="${1:-22}"
if [[ "$COUNT" == "-h" || "$COUNT" == "--help" ]]; then
  sed -n '2,10p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi
[[ "$COUNT" =~ ^[0-9]+$ && "$COUNT" -le 50 ]] || die "count must be 0-50"
[[ "$(get_state)" == "normal" ]] || die "Stop the exam first (examctl stop)."

BACKUP="$(mktemp)"
cp "$ES_PCS" "$BACKUP"
restore() {
  cp "$BACKUP" "$ES_PCS"
  rm -f "$BACKUP"
  echo "pcs.list restored."
}
trap restore EXIT

base="${LAB_SUBNET%.*}"
for i in $(seq 1 "$COUNT"); do
  pcs_add "fake-$(printf '%02d' "$i")" "$base.$(( 200 + i ))"
done
total="$(pcs_read | wc -l)"
echo "Scale test with $total PCs ($COUNT fake)."
fail=0

t0="$(date +%s)"
"$EXAMCTL" check | tail -1
t_check=$(( $(date +%s) - t0 ))
echo "check took ${t_check}s"
(( t_check <= 30 )) || { echo "FAIL: check slower than 30 s"; fail=1; }

t0="$(date +%s)"
out="$("$EXAMCTL" start --lab scale --allow-preset demo-portal 2>&1)" || true
t_start=$(( $(date +%s) - t0 ))
echo "$out"
echo "start took ${t_start}s"
(( t_start <= 30 )) || { echo "FAIL: start slower than 30 s"; fail=1; }

# Real PCs must be OK, fakes must FAIL in the readiness line.
while read -r name _; do
  if [[ "$name" == fake-* ]]; then
    grep -q "${name^^} FAIL" <<<"$out" || { echo "FAIL: $name should be FAIL"; fail=1; }
  else
    grep -q "${name^^} OK" <<<"$out" || { echo "FAIL: real PC $name not locked"; fail=1; }
  fi
done < <(pcs_read)

"$EXAMCTL" stop --force | tail -1
if (( fail == 0 )); then echo "SCALE TEST PASSED"; else echo "SCALE TEST FAILED"; exit 1; fi
