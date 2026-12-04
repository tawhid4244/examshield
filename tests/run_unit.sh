#!/usr/bin/env bash
# =============================================================================
# tests/run_unit.sh [filter] - tiny self-written test runner (no framework).
#
# Runs every function named test_* in tests/unit/test_*.sh, each one in its
# own subshell with a fresh fake root folder (ES_ROOT) and fake system commands
# (tests/mocks). A test passes when it finishes without error.
# =============================================================================
set -uo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
filter="${1:-}"
pass=0
fail=0
failed=()
for file in "$TESTS_DIR"/unit/test_*.sh; do
  if [[ -n "$filter" && "$file" != *"$filter"* ]]; then continue; fi
  mapfile -t funcs < <(grep -oE '^test_[a-zA-Z0-9_]+\(\)' "$file" | tr -d '()')
  for func in "${funcs[@]}"; do
    out="$(
      exec 2>&1
      set -euo pipefail
      # shellcheck source=unit/helpers.sh
      source "$TESTS_DIR/unit/helpers.sh"
      # shellcheck source=/dev/null
      source "$file"
      setup_env "$func"
      "$func"
    )"
    rc=$?
    if (( rc == 0 )); then
      pass=$(( pass + 1 ))
      echo "  PASS  $(basename "$file" .sh) :: $func"
    else
      fail=$(( fail + 1 ))
      failed+=("$(basename "$file" .sh)::$func")
      echo "  FAIL  $(basename "$file" .sh) :: $func"
      printf '%s\n' "$out" | sed 's/^/        | /'
    fi
  done
done
echo ""
echo "Unit tests: $pass passed, $fail failed"
if (( fail > 0 )); then
  printf '  failed: %s\n' "${failed[@]}"
  exit 1
fi
