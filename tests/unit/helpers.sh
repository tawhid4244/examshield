#!/usr/bin/env bash
# tests/unit/helpers.sh - setup + assert helpers for the unit tests.
# Each test runs in its own subshell; a failed assert ends that test with exit 1.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FIX="$REPO/tests/fixtures"

# setup_env <test-name> : fresh fake root folder + fake system commands.
setup_env() {
  TEST_TMP="$REPO/tests/tmp/$1"
  rm -rf "$TEST_TMP"
  mkdir -p "$TEST_TMP/root" "$TEST_TMP/mock_out" "$TEST_TMP/mock_state"
  export ES_ROOT="$TEST_TMP/root"
  export EXAMSHIELD_MOCK_BIN="$REPO/tests/mocks"
  export MOCK_LOG="$TEST_TMP/mock.log"
  export MOCK_OUT="$TEST_TMP/mock_out"
  export MOCK_STATE="$TEST_TMP/mock_state"
  export NO_COLOR=1
  unset EXAMSHIELD_DRYRUN MOCK_SSH_DOWN MOCK_NOAGENT MOCK_SUDO_HOSTS MOCK_CLOCK_SKEW
  echo "pc-test" >"$MOCK_OUT/hostname"
  : >"$MOCK_LOG"
}

# write_server_conf : a small server config + 3 lab PCs.
write_server_conf() {
  mkdir -p "$ES_ROOT/etc/examshield"
  cat >"$ES_ROOT/etc/examshield/examshield.conf" <<'EOF'
ROLE="server"
NET_MODE="central"
WAN_NIC="enp0s3"
LAB_NIC="enp0s8"
SERVER_IP="10.10.10.1"
LAB_SUBNET="10.10.10.0/24"
LAB_NAME="504"
PAIR_CODE="4829-13"
SSH_TIMEOUT=1
MAX_PARALLEL=10
EOF
  cat >"$ES_ROOT/etc/examshield/pcs.list" <<'EOF'
# test lab
pc-01 10.10.10.101 08:00:27:00:00:01
pc-02 10.10.10.102
pc-03 10.10.10.103
EOF
}

load_lib() {
  # shellcheck source=../../common/lib.sh
  source "$REPO/common/lib.sh"
  load_config
}

fail_test() {
  echo "ASSERT FAILED: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail_test "${3:-values differ}"$'\n'"  expected: [$1]"$'\n'"  actual:   [$2]"
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail_test "${3:-text not found}: [$2]"$'\n'"--- in ---"$'\n'"$1"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail_test "${3:-text should not be there}: [$2]"
}

# assert_file_eq <expected-file> <actual-text>
assert_file_eq() {
  local diffout
  if ! diffout="$(diff <(cat "$1") <(printf '%s\n' "$2"))"; then
    fail_test "output differs from $1"$'\n'"$diffout"
  fi
}

# assert_fails <command...> : the command must exit non-zero.
assert_fails() {
  if ( "$@" ) >/dev/null 2>&1; then
    fail_test "expected failure: $*"
  fi
}
