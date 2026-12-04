#!/usr/bin/env bash
# Unit tests: common/lib.sh (config, validation, presets, pcs.list, run_cmd).

test_config_defaults_and_override() {
  load_lib
  assert_eq "central" "$NET_MODE"
  assert_eq "10" "$MAX_PARALLEL"
  write_server_conf
  load_config
  assert_eq "504" "$LAB_NAME"
  assert_eq "1" "$SSH_TIMEOUT"
  assert_eq "student" "$STUDENT_USER" "default kept when not in file"
}

test_set_config_value_replaces_and_appends() {
  load_lib
  write_server_conf
  set_config_value LAB_NAME "lab-7"
  set_config_value NEW_KEY "hello"
  load_config
  assert_eq "lab-7" "$LAB_NAME"
  assert_eq "hello" "$NEW_KEY"
  assert_eq "1" "$(grep -c '^LAB_NAME=' "$ES_CONF")"
  assert_fails set_config_value LAB_NAME 'x"; rm -rf /'
  assert_fails set_config_value 'bad key' x
}

test_validation() {
  load_lib
  valid_ipv4 10.10.10.1 || fail_test "ip"
  valid_ipv4 255.255.255.255 || fail_test "ip max"
  assert_fails valid_ipv4 256.1.1.1
  assert_fails valid_ipv4 1.2.3
  assert_fails valid_ipv4 "1.2.3.4; rm"
  valid_domain exam.example.com || fail_test "domain"
  valid_domain portal.exam.lan || fail_test "local domain"
  assert_fails valid_domain "bad_domain.com"
  assert_fails valid_domain "-x.com"
  assert_fails valid_domain "nodot"
  assert_fails valid_domain 'a.com$(id)'
  valid_pair_code 4829-13 || fail_test "code"
  assert_fails valid_pair_code 482913
  valid_url "https://docs.google.com/forms/d/e/x/viewform?usp=sf" || fail_test "url"
  assert_fails valid_url "https://a.com/;reboot"
  assert_fails valid_url "ftp://a.com"
  valid_session_id 20261204-101500 || fail_test "session"
}

test_parse_sites_normalizes_and_rejects() {
  load_lib
  assert_eq $'exam.example.com\n1.2.3.4\nb.org' "$(parse_sites "HTTPS://Exam.Example.com/x, 1.2.3.4" "b.org")"
  assert_fails parse_sites "good.com,not a domain!"
  assert_fails parse_sites "999.1.1.1"
}

test_preset_expansion() {
  load_lib
  local out
  out="$(preset_entries google-forms)"
  assert_contains "$out" "docs.google.com"
  assert_contains "$out" "gstatic.com"
  assert_not_contains "$out" "#"
  assert_eq "portal.exam.lan" "$(preset_entries demo-portal)"
  assert_fails preset_entries nope
  assert_fails preset_entries "../etc/passwd"
}

test_domain_is_allowed() {
  load_lib
  domain_is_allowed ssl.gstatic.com gstatic.com docs.google.com || fail_test "subdomain"
  domain_is_allowed gstatic.com gstatic.com || fail_test "equal"
  assert_fails domain_is_allowed evilgstatic.com gstatic.com
  assert_fails domain_is_allowed google.com docs.google.com
}

test_pcs_list_read_add_remove() {
  load_lib
  write_server_conf
  echo "bad line here" >>"$ES_PCS"
  assert_eq $'pc-01 10.10.10.101 08:00:27:00:00:01\npc-02 10.10.10.102 -\npc-03 10.10.10.103 -' "$(pcs_read 2>/dev/null)"
  pcs_add pc-10 10.10.10.110 2>/dev/null
  pcs_add pc-02 10.10.10.122 2>/dev/null
  assert_eq $'pc-01 10.10.10.101 08:00:27:00:00:01\npc-02 10.10.10.122 -\npc-03 10.10.10.103 -\npc-10 10.10.10.110 -' "$(pcs_read)"
  pcs_remove pc-01
  assert_not_contains "$(pcs_read)" "pc-01"
  assert_fails pcs_add "bad name" 10.0.0.1
  assert_fails pcs_add pc-x 10.0.0.300
  assert_fails pcs_remove pc-99
  assert_eq "pc-03 10.10.10.103 -" "$(pcs_select pc-03)"
  assert_fails pcs_select pc-99
}

test_run_cmd_dry_run() {
  load_lib
  export EXAMSHIELD_DRYRUN=1
  assert_eq "[dry-run] nft -f /x" "$(run_cmd nft -f /x)"
  echo hi | write_file "$ES_ROOT/should-not-exist" 644 >/dev/null
  [[ ! -e "$ES_ROOT/should-not-exist" ]] || fail_test "dry-run wrote a file"
  unset EXAMSHIELD_DRYRUN
  echo hi | write_file "$ES_ROOT/x/y.txt" 600
  assert_eq "hi" "$(cat "$ES_ROOT/x/y.txt")"
}

test_mock_bin_is_first_in_path() {
  load_lib
  run_cmd systemctl restart dnsmasq
  assert_contains "$(cat "$MOCK_LOG")" "systemctl restart dnsmasq"
}
