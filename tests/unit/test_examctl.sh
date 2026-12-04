#!/usr/bin/env bash
# Unit tests: server/examctl (check / start / stop / status / allow / readiness)
# with mock ssh: 3 lab PCs, some of them unreachable.

EXAMCTL="$REPO/server/examctl"

test_check_table_and_summary() {
  write_server_conf
  export MOCK_SSH_DOWN="10.10.10.103"
  export MOCK_SUDO_HOSTS="10.10.10.102"
  local out
  out="$("$EXAMCTL" check)"
  assert_contains "$out" "PC           IP              AGENT    STATE   CLOCK   RESULT"
  assert_contains "$out" "pc-01        10.10.10.101    1.0.0    normal"
  assert_contains "$out" "READY"
  assert_contains "$out" "pc-02        10.10.10.102"
  assert_contains "$out" "NOT READY (student has sudo)"
  assert_contains "$out" "UNREACHABLE"
  assert_contains "$out" "READY 1 / NOT READY 1 / UNREACHABLE 1"
  # sorted by name: pc-01 line comes before pc-03
  [[ "$(grep -n pc-01 <<<"$out" | cut -d: -f1)" -lt "$(grep -n pc-03 <<<"$out" | cut -d: -f1)" ]] || fail_test "not sorted"
}

test_check_verdict_logic() {
  # shellcheck source=/dev/null
  source "$EXAMCTL"
  load_config
  local f="$TEST_TMP/st" now
  now="$(date +%s)"
  printf 'VERSION=1.0.0\nSTUDENT_EXISTS=yes\nSTUDENT_SUDO=no\nOTHER_SUDO=\nTIME=%s\n' "$now" >"$f"
  assert_eq "READY" "$(check_verdict 0 "$f" "$now")"
  assert_eq "UNREACHABLE" "$(check_verdict 255 "$f" "$now")"
  assert_eq "UNREACHABLE" "$(check_verdict 124 "$f" "$now")"
  assert_eq "NOT READY (agent not installed)" "$(check_verdict 1 /nonexistent "$now")"
  printf 'VERSION=1.0.0\nSTUDENT_EXISTS=yes\nSTUDENT_SUDO=no\nOTHER_SUDO=bob\nTIME=%s\n' "$(( now + 90 ))" >"$f"
  assert_eq "NOT READY (sudo users: bob)" "$(check_verdict 0 "$f" "$now")"
  printf 'VERSION=1.0.0\nSTUDENT_EXISTS=yes\nSTUDENT_SUDO=no\nOTHER_SUDO=\nTIME=%s\n' "$(( now + 90 ))" >"$f"
  assert_eq "READY (warn: clock differs 90s)" "$(check_verdict 0 "$f" "$now")"
  printf 'STATE=exam\nFW=ok\nUSB=blocked\nAPPBLOCK=active\n' >"$f"
  exam_ok 0 "$f" || fail_test "locked PC not OK"
  printf 'STATE=exam\nFW=missing\nUSB=blocked\nAPPBLOCK=active\n' >"$f"
  assert_fails exam_ok 0 "$f"
}

test_start_output_format() {
  write_server_conf
  export MOCK_SSH_DOWN="10.10.10.103"
  local out
  out="$("$EXAMCTL" start --lab 504 --allow-preset demo-portal --allow 142.250.1.10 2>&1)"
  assert_contains "$out" "[1/5] SSH to 3 lab PCs ........ FAIL (pc-03)"
  assert_contains "$out" "[2/5] USB + app lock .......... OK"
  assert_contains "$out" "[3/5] DNS + gateway policy .... OK"
  assert_contains "$out" "[4/5] Readiness: PC-01 OK  PC-02 OK  PC-03 FAIL"
  assert_contains "$out" "[5/5] Logging ................. ON"
  assert_contains "$out" "EXAM MODE: ACTIVE   (lab 504, 3 PCs,"
  assert_contains "$out" "1 PC(s) not locked: pc-03"
  # server side
  assert_eq "exam" "$(cat "$ES_ROOT/etc/examshield/state")"
  assert_eq "exam" "$(cat "$ES_ROOT/var/www/examshield/examshield/state/mode")"
  assert_contains "$(cat "$ES_ROOT/var/www/examshield/examshield/state/allow-ips.txt")" "142.250.1.10"
  assert_contains "$(cat "$ES_ROOT/etc/dnsmasq.d/examshield.conf")" "address=/#/"
  assert_contains "$(cat "$ES_ROOT/var/lib/examshield/firewall-gateway.nft")" "chain forward"
  assert_contains "$(cat "$MOCK_LOG")" "examshield-agent lock --allow-ips 142.250.1.10"
  # session record
  local id
  id="$(cat "$ES_ROOT/var/lib/examshield/current_session")"
  assert_contains "$(cat "$ES_ROOT/var/lib/examshield/sessions/$id/session.env")" 'S_LAB="504"'
  assert_contains "$(cat "$ES_ROOT/var/lib/examshield/sessions/$id/session.env")" 'S_ALLOWED="142.250.1.10,portal.exam.lan"'
}

test_start_all_ok_and_rejects_second_start() {
  write_server_conf
  local out
  out="$("$EXAMCTL" start --lab 504 --allow exam.example.com 2>&1)"
  assert_contains "$out" "[1/5] SSH to 3 lab PCs ........ OK"
  assert_contains "$out" "PC-01 OK  PC-02 OK  PC-03 OK"
  assert_not_contains "$out" "WARNING"
  assert_fails "$EXAMCTL" start --lab 504
}

test_start_rejects_bad_input() {
  write_server_conf
  assert_fails "$EXAMCTL" start --allow "evil.com;reboot"
  assert_fails "$EXAMCTL" start --allow-preset "../../etc"
  assert_fails "$EXAMCTL" start --lab "a b"
  assert_fails "$EXAMCTL" start --only pc-99
  [[ ! -f "$ES_ROOT/etc/examshield/state" ]] || fail_test "bad input changed state"
}

test_stop_needs_force_when_unreachable() {
  write_server_conf
  "$EXAMCTL" start --lab 504 --allow a.com >/dev/null 2>&1
  export MOCK_SSH_DOWN="10.10.10.102"
  assert_fails "$EXAMCTL" stop
  assert_eq "exam" "$(cat "$ES_ROOT/etc/examshield/state")" "stop without --force changes nothing"
  local out
  out="$("$EXAMCTL" stop --force 2>&1)"
  assert_contains "$out" "[1/3] Unlock 3 lab PCs ........ OK (unreachable: pc-02)"
  assert_contains "$out" "[2/3] DNS + gateway normal .... OK"
  assert_contains "$out" "EXAM MODE: OFF"
  assert_eq "normal" "$(cat "$ES_ROOT/etc/examshield/state")"
  assert_eq "normal" "$(cat "$ES_ROOT/var/www/examshield/examshield/state/mode")"
  assert_not_contains "$(cat "$ES_ROOT/etc/dnsmasq.d/examshield.conf")" "address=/#/"
  local id
  id="$(cat "$ES_ROOT/var/lib/examshield/current_session")"
  assert_contains "$(cat "$ES_ROOT/var/lib/examshield/sessions/$id/session.env")" "S_END="
}

test_stop_only_keeps_exam() {
  write_server_conf
  "$EXAMCTL" start --lab 504 >/dev/null 2>&1
  local out
  out="$("$EXAMCTL" stop --only pc-02)"
  assert_contains "$out" "Exam mode is still ACTIVE"
  assert_eq "exam" "$(cat "$ES_ROOT/etc/examshield/state")"
  assert_eq "normal" "$(cat "$MOCK_STATE/10.10.10.102")"
  assert_eq "exam" "$(cat "$MOCK_STATE/10.10.10.101")"
}

test_status_output() {
  write_server_conf
  "$EXAMCTL" start --lab 504 --allow a.com >/dev/null 2>&1
  export MOCK_SSH_DOWN="10.10.10.103"
  local out
  out="$("$EXAMCTL" status)"
  assert_contains "$out" "Mode:     EXAM (active)"
  assert_contains "$out" "(lab 504)"
  assert_contains "$out" "Allowed:  a.com"
  assert_contains "$out" "pc-01        10.10.10.101    exam         ok        blocked  active"
  assert_contains "$out" "pc-03        10.10.10.103    UNREACHABLE"
}

test_allow_disallow_allowed() {
  write_server_conf
  "$EXAMCTL" allow a.com,b.org >/dev/null
  "$EXAMCTL" allow 1.2.3.4 >/dev/null
  assert_eq $'a.com\nb.org\n1.2.3.4' "$(cat "$ES_ROOT/etc/examshield/allowed.list")"
  "$EXAMCTL" disallow b.org >/dev/null
  assert_eq $'a.com\n1.2.3.4' "$(cat "$ES_ROOT/etc/examshield/allowed.list")"
  "$EXAMCTL" allow --replace c.net >/dev/null
  assert_eq "c.net" "$(cat "$ES_ROOT/etc/examshield/allowed.list")"
  assert_fails "$EXAMCTL" allow "not valid!"
  local out
  out="$("$EXAMCTL" allowed)"
  assert_contains "$out" "c.net"
  assert_contains "$out" "google-forms"
}

test_allow_live_during_exam_pushes_refresh() {
  write_server_conf
  "$EXAMCTL" start --lab 504 --allow a.com >/dev/null 2>&1
  : >"$MOCK_LOG"
  assert_contains "$("$EXAMCTL" allow 9.9.9.9)" "Applied live"
  assert_contains "$(cat "$MOCK_LOG")" "nft add element inet examshield allow4 { 9.9.9.9 }"
  assert_contains "$(cat "$MOCK_LOG")" "examshield-agent refresh"
  assert_contains "$(cat "$ES_ROOT/var/www/examshield/examshield/state/allow-ips.txt")" "9.9.9.9"
}

test_add_remove_list_discover() {
  write_server_conf
  "$EXAMCTL" add pc-09 10.10.10.109 >/dev/null
  assert_contains "$("$EXAMCTL" list)" "pc-09"
  "$EXAMCTL" remove pc-09 >/dev/null
  assert_not_contains "$("$EXAMCTL" list)" "pc-09"
  assert_fails "$EXAMCTL" add "x y" 1.1.1.1
  # discover from dnsmasq leases: .120 answers, .121 is a phone (no key -> unreachable)
  mkdir -p "$ES_ROOT/var/lib/misc"
  printf '1700000000 08:00:27:aa:bb:cc 10.10.10.120 pc20 *\n1700000000 08:00:27:aa:bb:dd 10.10.10.121 phone *\n' >"$ES_ROOT/var/lib/misc/dnsmasq.leases"
  export MOCK_SSH_DOWN="10.10.10.121"
  local out
  out="$("$EXAMCTL" discover)"
  assert_contains "$out" "Discovered 1 lab PC(s)"
  assert_contains "$(cat "$ES_ROOT/etc/examshield/pcs.list")" "pc-120 10.10.10.120 08:00:27:aa:bb:cc"
  assert_not_contains "$(cat "$ES_ROOT/etc/examshield/pcs.list")" "10.10.10.121"
}

test_test_site_suggests_missing_domains() {
  write_server_conf
  local out
  out="$("$EXAMCTL" test-site https://exam.example.com/form 2>&1)"
  assert_contains "$out" "RES fonts.example.com BLOCKED"
  assert_contains "$out" "sudo examctl allow fonts.example.com"
  assert_fails "$EXAMCTL" test-site "javascript:alert(1)"
}

test_help_everywhere() {
  write_server_conf
  assert_contains "$("$EXAMCTL" --help)" "examctl check"
  assert_contains "$("$EXAMCTL" start --help)" "--allow-preset"
  assert_contains "$("$EXAMCTL" stop --help)" "--force"
  assert_fails "$EXAMCTL" bogus
}
