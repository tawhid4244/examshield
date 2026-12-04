#!/usr/bin/env bash
# Unit tests: client/examshield-agent (lock, unlock, status, repair, app blocker,
# USB event, student policy) with fake system commands.

AGENT="$REPO/client/examshield-agent"

write_client_conf() {
  mkdir -p "$ES_ROOT/etc/examshield"
  cat >"$ES_ROOT/etc/examshield/examshield.conf" <<'EOF'
ROLE="client"
SERVER_IP="10.10.10.1"
PC_NAME="pc-01"
LOCAL_ADMINS="labadmin"
EOF
  echo "default via 10.10.10.1 dev enp0s3 proto dhcp" >"$MOCK_OUT/ip"
}

test_lock_writes_everything() {
  write_client_conf
  local out
  out="$("$AGENT" lock --allow-ips 142.250.1.10,142.250.1.11)"
  assert_eq "LOCKED" "$out"
  assert_eq "exam" "$(cat "$ES_ROOT/etc/examshield/state")"
  assert_contains "$(cat "$ES_ROOT/etc/modprobe.d/examshield.conf")" "install usb_storage /bin/false"
  assert_contains "$(cat "$ES_ROOT/etc/modprobe.d/examshield.conf")" "install uas /bin/false"
  assert_contains "$(cat "$ES_ROOT/etc/udev/rules.d/99-examshield-usb.rules")" 'ATTR{bInterfaceClass}=="08"'
  assert_contains "$(cat "$ES_ROOT/var/lib/examshield/firewall-pc.nft")" "elements = { 142.250.1.10, 142.250.1.11 }"
  local log
  log="$(cat "$MOCK_LOG")"
  assert_contains "$log" "modprobe -r usb_storage"
  assert_contains "$log" "nft -f"
  assert_contains "$log" "resolvectl dns enp0s3 10.10.10.1"
  assert_contains "$log" "systemctl start examshield-appblock.service"
  assert_not_contains "$log" "hid" "never touch keyboard/mouse"
}

test_lock_rejects_bad_ips() {
  write_client_conf
  assert_fails "$AGENT" lock --allow-ips "1.2.3.4,1.2.3.4;reboot"
  [[ ! -f "$ES_ROOT/etc/examshield/state" ]] || fail_test "state changed after bad input"
}

test_lock_fail_closed_when_server_offline() {
  write_client_conf
  export MOCK_RC_curl=7
  "$AGENT" lock >/dev/null
  assert_eq "exam" "$(cat "$ES_ROOT/etc/examshield/state")"
  assert_not_contains "$(cat "$ES_ROOT/var/lib/examshield/firewall-pc.nft")" "elements" "no server = nothing allowed"
}

test_unlock_restores() {
  write_client_conf
  "$AGENT" lock --allow-ips 1.2.3.4 >/dev/null
  assert_eq "UNLOCKED" "$("$AGENT" unlock)"
  assert_eq "normal" "$(cat "$ES_ROOT/etc/examshield/state")"
  [[ ! -f "$ES_ROOT/etc/modprobe.d/examshield.conf" ]] || fail_test "modprobe file still there"
  [[ ! -f "$ES_ROOT/etc/udev/rules.d/99-examshield-usb.rules" ]] || fail_test "udev rule still there"
  local log
  log="$(cat "$MOCK_LOG")"
  assert_contains "$log" "nft delete table inet examshield_pc"
  assert_contains "$log" "resolvectl revert enp0s3"
  assert_contains "$log" "systemctl stop examshield-appblock.service"
}

test_status_and_student_sudo() {
  write_client_conf
  printf 'student:x:1001:1001::/home/student:/bin/bash\nlabadmin:x:1000:1000::/home/labadmin:/bin/bash\nbob:x:1002:1002::/home/bob:/bin/bash\n' >"$MOCK_OUT/getent"
  echo "student sudo" >"$MOCK_OUT/id"
  local out
  out="$("$AGENT" status)"
  assert_contains "$out" "STATE=normal"
  assert_contains "$out" "VERSION=$(cat "$REPO/VERSION")"
  assert_contains "$out" "NAME=pc-01"
  assert_contains "$out" "STUDENT_SUDO=yes"
  assert_contains "$out" "OTHER_SUDO=bob" "bob has sudo, labadmin is allowed"
  echo "student users" >"$MOCK_OUT/id"
  out="$("$AGENT" status)"
  assert_contains "$out" "STUDENT_SUDO=no"
  assert_contains "$out" "OTHER_SUDO="
}

test_repair_restores_missing_firewall() {
  write_client_conf
  "$AGENT" lock --allow-ips 1.2.3.4 >/dev/null
  printf 'exam\n' >"$MOCK_OUT/curl"
  : >"$MOCK_LOG"
  # nft list table fails = the firewall table was deleted by hand.
  export MOCK_RC_nft_list=1
  local out
  out="$("$AGENT" repair)"
  assert_contains "$out" "REPAIRED: firewall"
  assert_contains "$(cat "$MOCK_LOG")" "nft -f"
}

test_repair_unlocks_when_server_says_normal() {
  write_client_conf
  "$AGENT" lock --allow-ips 1.2.3.4 >/dev/null
  printf 'normal\n' >"$MOCK_OUT/curl"
  assert_contains "$("$AGENT" repair)" "UNLOCKED"
  assert_eq "normal" "$(cat "$ES_ROOT/etc/examshield/state")"
}

test_appblock_kills_and_logs() {
  write_client_conf
  printf '  101 student  telegram-deskto\n  102 student  firefox\n  103 student  Discord\n' >"$MOCK_OUT/ps"
  # shellcheck source=/dev/null
  source "$AGENT"
  load_config
  export EXAMSHIELD_DRYRUN=0
  kill() { echo "kill $*" >>"$MOCK_LOG"; }
  appblock_scan_once
  local log
  log="$(cat "$MOCK_LOG")"
  assert_contains "$log" "kill -9 101"
  assert_contains "$log" "kill -9 103"
  assert_not_contains "$log" "kill -9 102"
  assert_contains "$(cat "$VIOLATION_LOG")" ",pc-01,APP_KILLED,student,telegram-deskto(101)"
  assert_eq 2 "$(wc -l <"$VIOLATION_LOG" | tr -d ' ')"
}

test_usb_event_logs_violation() {
  write_client_conf
  echo "student  tty2  2026-12-04 10:00" >"$MOCK_OUT/who"
  "$AGENT" usb-event 1-1:1.0
  assert_contains "$(cat "$ES_ROOT/var/log/examshield/violations.csv")" ",pc-01,USB_STORAGE,student,device 1-1:1.0"
}

test_agent_help_and_bad_command() {
  write_client_conf
  assert_contains "$("$AGENT" --help)" "lock [--allow-ips"
  assert_fails "$AGENT" fly
  assert_fails "$AGENT" collect --since "1; reboot"
}
