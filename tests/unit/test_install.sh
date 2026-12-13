#!/usr/bin/env bash
# Unit tests: examshield-install (flag parsing, dry-run install plans, uninstall plan).

INSTALLER="$REPO/examshield-install"

load_installer() {
  # shellcheck source=/dev/null
  source "$INSTALLER"
}

test_flag_parsing() {
  load_installer
  parse_install_args --role client --server 10.10.10.1 --code 4829-13 --yes
  assert_eq "client" "$OPT_ROLE"
  assert_eq "10.10.10.1" "$OPT_SERVER"
  assert_eq "4829-13" "$OPT_CODE"
  assert_eq "1" "$OPT_YES"
  OPT_ROLE=""
  parse_install_args --role teacher --mode lan
  assert_eq "server" "$OPT_ROLE"
  assert_eq "lan" "$OPT_MODE"
}

test_flag_validation() {
  load_installer
  assert_fails parse_install_args --role hacker
  assert_fails parse_install_args --mode wifi
  assert_fails parse_install_args --server "1.2.3.4;id"
  assert_fails parse_install_args --code 12345
  assert_fails parse_install_args --lab-nic 'eth0$(id)'
  assert_fails parse_install_args --whatever
  assert_contains "$("$INSTALLER" --help)" "--role server"
}

test_client_install_plan_dry_run() {
  local out
  echo "default via 10.10.10.1 dev enp0s3" >"$MOCK_OUT/ip"
  export MOCK_RC_id=1   # fresh PC: examadmin and student do not exist yet
  out="$("$INSTALLER" --dry-run --role client --server 10.10.10.1 --code 4829-13 --yes 2>&1)"
  assert_contains "$out" "apt-get install -y -q nftables curl openssh-server"
  assert_contains "$out" "useradd -m -s /bin/bash -c ExamShield remote admin examadmin"
  assert_contains "$out" "usermod -p * examadmin"
  assert_contains "$out" "write $ES_ROOT/home/examadmin/.ssh/authorized_keys (mode 600)"
  assert_contains "$out" "visudo -cf"
  assert_contains "$out" "write $ES_ROOT/etc/sudoers.d/examshield (mode 440)"
  assert_contains "$out" "systemctl enable --now examshield-repair.timer"
  assert_contains "$out" "useradd -m -s /bin/bash -c Exam student student"
  assert_contains "$out" "LAB PC installed"
  # nothing was really written
  [[ ! -e "$ES_ROOT/etc/sudoers.d/examshield" ]] || fail_test "dry-run wrote sudoers"
}

test_sudoers_line_is_restricted() {
  load_installer
  load_config
  assert_eq "examadmin ALL=(root) NOPASSWD: /usr/local/sbin/examshield-agent" "$(sudoers_line)"
}

test_client_wrong_code_gives_clear_error() {
  load_installer
  load_config
  printf '404' >"$MOCK_OUT/curl"
  local out
  out="$(download_server_key 10.10.10.1 1111-11 2>&1)" && fail_test "should fail"
  assert_contains "$out" "Wrong pairing code"
}

test_server_install_plan_dry_run_central() {
  local out
  out="$("$INSTALLER" --dry-run --role server --mode central --wan-nic enp0s3 --lab-nic enp0s8 --lab 504 --yes 2>&1)"
  assert_contains "$out" "write $ES_ROOT/etc/netplan/60-examshield.yaml (mode 600)"
  assert_contains "$out" "sysctl -w net.ipv4.ip_forward=1"
  assert_contains "$out" "apt-get install -y -q dnsmasq nginx nftables"
  assert_contains "$out" "ssh-keygen -q -t ed25519"
  assert_contains "$out" "nft -f"
  assert_contains "$out" "systemctl enable --now examshield-allowsync.timer"
  assert_contains "$out" "systemctl enable --now fcgiwrap.socket"
  assert_contains "$out" "systemctl enable --now examshield-spoold.service"
  assert_contains "$out" "TEACHER SERVER installed"
  assert_contains "$out" "--role client --server 10.10.10.1 --code"
}

test_server_lan_mode_has_no_dhcp_no_nat() {
  local out
  echo "default via 192.168.1.1 dev enp0s3" >"$MOCK_OUT/ip"
  out="$("$INSTALLER" --dry-run --role server --mode lan --yes 2>&1)"
  assert_not_contains "$out" "netplan"
  assert_not_contains "$out" "ip_forward=1"
  assert_contains "$out" "Network mode : lan"
}

test_uninstall_plans() {
  local out
  mkdir -p "$ES_ROOT/etc/examshield"
  echo 'ROLE="server"' >"$ES_ROOT/etc/examshield/examshield.conf"
  out="$("$INSTALLER" --dry-run --uninstall 2>&1)"
  assert_contains "$out" "systemctl disable --now examshield-allowsync.timer"
  assert_contains "$out" "rm -f $ES_ROOT/etc/dnsmasq.d/examshield.conf"
  assert_contains "$out" "sysctl -w net.ipv4.ip_forward=0"
  assert_contains "$out" "rm -rf $ES_ROOT/usr/local/lib/examshield"
  echo 'ROLE="client"' >"$ES_ROOT/etc/examshield/examshield.conf"
  out="$("$INSTALLER" --dry-run --uninstall 2>&1)"
  assert_contains "$out" "rm -f $ES_ROOT/etc/sudoers.d/examshield"
  assert_contains "$out" "usermod -L -e 1 examadmin"
  out="$("$INSTALLER" --dry-run --uninstall --remove-users 2>&1)"
  assert_contains "$out" "userdel -r examadmin"
}

test_pair_code_format() {
  load_lib
  # shellcheck source=../../server/pairing.sh
  source "$REPO/server/pairing.sh"
  local a b
  a="$(pair_new_code)"
  b="$(pair_new_code)"
  valid_pair_code "$a" || fail_test "bad code $a"
  [[ "$a" != "$b" ]] || fail_test "codes should be random"
}

test_server_publishes_one_line_lab_pc_installer() {
  local out
  out="$("$INSTALLER" --dry-run --role server --mode central --wan-nic enp0s3 --lab-nic enp0s8 --yes 2>&1)"
  assert_contains "$out" "tar -czf $ES_ROOT/var/www/examshield/examshield/pkg/examshield.tar.gz"
  assert_contains "$out" "write $ES_ROOT/var/www/examshield/examshield/join.sh (mode 644)"
  assert_contains "$out" "wget -nv -O- 10.10.10.1/join | sudo bash -s "
}

test_join_script_is_rendered_and_checks_input() {
  load_lib
  # shellcheck source=../../server/pairing.sh
  source "$REPO/server/pairing.sh"
  INSTALL_DIR="$TEST_TMP/lib/examshield"
  mkdir -p "$INSTALL_DIR"
  echo "fake installer" >"$INSTALL_DIR/examshield-install"
  SERVER_IP="192.168.0.105"
  PAIR_CODE="4829-13"
  pair_publish_join
  local web="$ES_ROOT/var/www/examshield/examshield" out
  assert_contains "$(tar -tzf "$web/pkg/examshield.tar.gz")" "examshield/examshield-install"
  assert_contains "$(cat "$web/join.sh")" 'SERVER="192.168.0.105"'
  assert_not_contains "$(cat "$web/join.sh")" "@SERVER@"
  assert_eq "wget -nv -O- 192.168.0.105/join | sudo bash -s 4829-13" "$(join_command)"
  out="$(bash "$web/join.sh" 2>&1)" && fail_test "no code must fail"
  assert_contains "$out" "looks like 4829-13"
  out="$(bash "$web/join.sh" '1234-56;id' 2>&1)" && fail_test "bad code must fail"
  assert_contains "$out" "Usage:"
}

test_apt_install_skips_installed_and_survives_failed_update() {
  load_installer
  export MOCK_RC_dpkg=0   # everything already installed
  apt_install nftables curl
  assert_not_contains "$(cat "$MOCK_LOG")" "apt-get" "nothing to install = no apt-get at all"
  export MOCK_RC_dpkg=1 MOCK_RC_apt_get_update=1   # missing + "apt-get update" fails
  apt_install curl 2>/dev/null
  assert_contains "$(cat "$MOCK_LOG")" "apt-get install -y -q curl"
  export MOCK_RC_apt_get_install=1
  local out
  out="$(apt_install curl 2>&1)" && fail_test "failed install must stop"
  assert_contains "$out" "needs internet"
}

test_server_suggests_lan_mode_without_second_wired_card() {
  load_installer
  default_route_nic() { echo wlp2s0; }
  # Wi-Fi laptop: Wi-Fi + unplugged ethernet + docker bridge -> no lab card
  printf '%s\n' "1: lo: <LOOPBACK,UP> state UNKNOWN" "2: wlp2s0: <UP> state UP" \
    "3: enp1s0: <NO-CARRIER,UP> state DOWN" "4: docker0: <UP> state UP" >"$MOCK_OUT/ip"
  has_lab_nic && fail_test "Wi-Fi laptop has no lab card"
  # VirtualBox server: second card on the internal network
  default_route_nic() { echo enp0s3; }
  printf '%s\n' "1: lo: <LOOPBACK,UP> state UNKNOWN" "2: enp0s3: <UP> state UP" \
    "3: enp0s8: <UP> state UP" >"$MOCK_OUT/ip"
  has_lab_nic || fail_test "enp0s8 is a lab card"
}
