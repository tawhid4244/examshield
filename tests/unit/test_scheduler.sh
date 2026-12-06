#!/usr/bin/env bash
# Unit tests: CPU scheduling (server/scheduler.sh) and the SJF/FCFS order of the
# real parallel engine (common/lib.sh). Uses the classic textbook example:
#   P1 = 24, P2 = 3, P3 = 3 (all arrive at 0)
#   FCFS avg waiting = (0 + 24 + 27) / 3 = 17
#   SJF  avg waiting = (6 + 0 + 3) / 3  = 3
#   RR q=4 avg waiting = (6 + 4 + 7) / 3 = 5.67

load_sched() {
  load_lib
  # shellcheck source=../../server/scheduler.sh
  source "$REPO/server/scheduler.sh"
}

test_fcfs_textbook() {
  load_sched
  assert_eq $'P1 24 0 24\nP2 3 24 27\nP3 3 27 30' "$(sched_fcfs "P1 24" "P2 3" "P3 3")"
  # summary works in seconds: 17 ms average = 0.02 s, so use ms*1000 for readable numbers
  assert_eq "17.00 27.00 30.00" "$(sched_fcfs "P1 24000" "P2 3000" "P3 3000" | sched_summary)"
}

test_sjf_textbook() {
  load_sched
  assert_eq $'P2 3 0 3\nP3 3 3 6\nP1 24 6 30' "$(sched_sjf "P1 24" "P2 3" "P3 3")"
  assert_eq "3.00 13.00 30.00" "$(sched_sjf "P1 24000" "P2 3000" "P3 3000" | sched_summary)"
}

test_round_robin_textbook() {
  load_sched
  assert_eq $'P1 24 6 30\nP2 3 4 7\nP3 3 7 10' "$(sched_rr 4 "P1 24" "P2 3" "P3 3")"
  assert_eq "5.67 15.67 30.00" "$(sched_rr 4000 "P1 24000" "P2 3000" "P3 3000" | sched_summary)"
  # burst 0 must not hang the loop
  assert_eq $'A 0 0 0\nB 2 0 2' "$(sched_rr 4 "A 0" "B 2")"
}

test_slots_engine() {
  load_sched
  # 2 slots: FCFS order puts the long job first, SJF lets the short ones finish early
  assert_eq $'A 10 0 10\nB 2 0 2\nC 2 2 4' "$(sched_slots 2 "A 10" "B 2" "C 2")"
  local out
  out="$(sched_report 2 4 "pc-01 5000" "pc-02 200" "pc-03 300")"
  assert_contains "$out" "FCFS"
  assert_contains "$out" "SJF (non-preemptive)"
  assert_contains "$out" "Round Robin (q=4ms)"
  assert_contains "$out" "2 slots (MAX_PARALLEL)"
}

test_engine_uses_sjf_order() {
  load_lib
  mkdir -p "$(dirname "$BURST_FILE")"
  printf 'pc-01 5000\npc-02 100\npc-03 900\n' >"$BURST_FILE"
  SCHED_POLICY=sjf
  assert_eq $'pc-04 10.0.0.4 -\npc-02 10.0.0.2 -\npc-03 10.0.0.3 -\npc-01 10.0.0.1 -' \
    "$(sched_order "pc-01 10.0.0.1 -" "pc-02 10.0.0.2 -" "pc-03 10.0.0.3 -" "pc-04 10.0.0.4 -")" \
    "unknown PC (0 ms) first, then shortest burst first"
  SCHED_POLICY=fcfs
  assert_eq $'pc-01 10.0.0.1 -\npc-02 10.0.0.2 -' "$(sched_order "pc-01 10.0.0.1 -" "pc-02 10.0.0.2 -")"
}

test_engine_records_and_saves_bursts() {
  load_lib
  SCHED_POLICY=fcfs
  MAX_PARALLEL=1
  job() { sleep 0; }
  parallel_run job "$TEST_TMP/res" "a 1.1.1.1" "b 1.1.1.2"
  [[ "$(cat "$TEST_TMP/res/a.ms")" =~ ^[0-9]+$ ]] || fail_test "no burst time recorded"
  assert_eq $'a\nb' "$(cat "$TEST_TMP/res/.order")" "FCFS dispatch order"
  burst_save "$TEST_TMP/res" "a 1.1.1.1" "b 1.1.1.2"
  echo 7 >"$TEST_TMP/res/a.ms"
  burst_save "$TEST_TMP/res" "a 1.1.1.1"
  assert_eq "7" "$(burst_of a)" "new value replaces the old one"
  assert_eq "1" "$(grep -c '^a ' "$BURST_FILE")"
  assert_eq "0" "$(burst_of unknown-pc)"
}

test_examctl_check_saves_bursts_and_sched_report() {
  write_server_conf
  export MOCK_SSH_DOWN="10.10.10.103"
  assert_fails "$REPO/server/examctl" sched-report
  "$REPO/server/examctl" check >/dev/null
  local burst="$ES_ROOT/var/lib/examshield/burst-times.txt"
  assert_eq "3" "$(awk 'NF == 2' "$burst" | wc -l | tr -d ' ')" "one burst time per PC"
  local out
  out="$("$REPO/server/examctl" sched-report --quantum 50)"
  assert_contains "$out" "FCFS"
  assert_contains "$out" "SJF (non-preemptive)"
  assert_contains "$out" "Round Robin (q=50ms)"
  assert_contains "$out" "SCHED_POLICY=sjf"
  assert_fails "$REPO/server/examctl" sched-report --quantum abc
}
