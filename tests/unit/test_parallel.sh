#!/usr/bin/env bash
# Unit tests: parallel engine + SSH wrapper (mock ssh, some hosts time out).

test_parallel_dead_hosts_do_not_block() {
  load_lib
  write_server_conf
  load_config
  export MOCK_SSH_DOWN="10.10.10.102 10.10.10.104"
  export MOCK_SSH_DELAY=2
  local -a pcs=("pc-01 10.10.10.101" "pc-02 10.10.10.102" "pc-03 10.10.10.103" "pc-04 10.10.10.104" "pc-05 10.10.10.105")
  job() { pc_ssh "$2" status; }
  local t0 secs
  MAX_PARALLEL=5
  t0="$(date +%s)"
  parallel_run job "$TEST_TMP/res" "${pcs[@]}"
  secs=$(( $(date +%s) - t0 ))
  assert_eq 0 "$(pc_rc "$TEST_TMP/res" pc-01)"
  assert_eq 255 "$(pc_rc "$TEST_TMP/res" pc-02)"
  assert_eq 0 "$(pc_rc "$TEST_TMP/res" pc-03)"
  assert_eq 255 "$(pc_rc "$TEST_TMP/res" pc-04)"
  assert_eq "exam" "$( echo exam >"$MOCK_STATE/10.10.10.105"; pc_ssh 10.10.10.105 status | grep STATE | cut -d= -f2)"
  # Two dead hosts that wait 2 s each, in parallel: well under 2+2 s plus overhead.
  (( secs < 8 )) || fail_test "parallel run took ${secs}s"
}

test_parallel_respects_max_parallel() {
  load_lib
  MAX_PARALLEL=2
  job() { echo "start $1 $(date +%s%N)" >>"$TEST_TMP/order"; sleep 1; }
  local t0 secs
  t0="$(date +%s)"
  parallel_run job "$TEST_TMP/res" "a 1.1.1.1" "b 1.1.1.2" "c 1.1.1.3" "d 1.1.1.4"
  secs=$(( $(date +%s) - t0 ))
  assert_eq 4 "$(wc -l <"$TEST_TMP/order" | tr -d ' ')"
  (( secs >= 2 )) || fail_test "4 jobs x 1 s with 2 slots must take >= 2 s (took $secs)"
}

test_pc_ssh_command_line() {
  load_lib
  write_server_conf
  load_config
  pc_ssh 10.10.10.101 status >/dev/null
  local call
  call="$(grep '^ssh ' "$MOCK_LOG")"
  assert_contains "$call" "BatchMode=yes"
  assert_contains "$call" "ConnectTimeout=1"
  assert_contains "$call" "examadmin@10.10.10.101 sudo -n /usr/local/sbin/examshield-agent status"
}
