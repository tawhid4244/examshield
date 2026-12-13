#!/usr/bin/env bash
# =============================================================================
# tools/check.sh - the whole PHASE-1 quality gate in one command:
#   1. no Windows line endings (CR) anywhere
#   2. bash -n (syntax) on every shell script
#   3. shellcheck (if installed)
#   4. unit tests
#   5. release build (dist/)
# Exit code 0 = everything passed.
# =============================================================================
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; fi
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
status=0

step() { printf '\n== %s ==\n' "$*"; }

# All text files we ship (git if available, else find).
list_files() {
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git ls-files --cached --others --exclude-standard
  else
    find . -type f ! -path './.git/*' ! -path './dist/*' ! -path './tests/tmp/*' | sed 's#^\./##'
  fi
}

# SC2034 is off: config variables are set in one file and used in another.
# Shell scripts = files whose first line is a bash shebang.
list_scripts() {
  local f
  while read -r f; do
    [[ -f "$f" ]] || continue
    [[ "$f" == *.run ]] && continue   # built installer: a script header + data, checked by its own test
    if head -1 "$f" | grep -q '^#!/usr/bin/env bash'; then echo "$f"; fi
  done < <(list_files)
}

step "1/5 Line endings (LF only)"
# Count CR bytes with tr (Git Bash turns $'\r' into an empty pattern inside $(...)).
has_cr() { [[ "$(tr -cd '\015' <"$1" | wc -c)" -gt 0 ]]; }
cr_files="$(list_files | while read -r f; do if [[ -f "$f" ]] && has_cr "$f"; then echo "$f"; fi; done)"
if [[ -n "$cr_files" ]]; then
  echo "FAIL: CR characters found in:"; echo "$cr_files"; status=1
else
  echo "OK"
fi

step "2/5 bash -n"
n=0
while read -r f; do
  n=$(( n + 1 ))
  bash -n "$f" || { echo "FAIL: $f"; status=1; }
done < <(list_scripts)
echo "checked $n scripts"

step "3/5 shellcheck"
SC="$(command -v shellcheck || true)"
if [[ -z "$SC" ]]; then
  for c in "$LOCALAPPDATA"/Microsoft/WinGet/Packages/koalaman.shellcheck*/shellcheck.exe; do
    [[ -x "$c" ]] && SC="$c"
  done
fi
if [[ -n "$SC" ]]; then
  mapfile -t scripts < <(list_scripts | grep -v '^tests/')
  if "$SC" -x -S warning -e SC1091,SC1090,SC2034 "${scripts[@]}"; then echo "OK"; else echo "FAIL"; status=1; fi
else
  echo "SKIPPED: shellcheck not installed"
fi

step "4/5 Unit tests"
bash tests/run_unit.sh | tail -3 || status=1
[[ "${PIPESTATUS[0]}" == 0 ]] || status=1

step "5/5 Release build"
bash tools/make-release.sh || status=1

echo ""
if (( status == 0 )); then echo "CHECK PASSED"; else echo "CHECK FAILED"; fi
exit "$status"
