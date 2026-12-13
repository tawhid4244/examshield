#!/usr/bin/env bash
# Unit tests: firewall rule generation + dnsmasq config generation (golden files).

load_rules() {
  load_lib
  # shellcheck source=../../client/firewall-pc.sh
  source "$REPO/client/firewall-pc.sh"
  # shellcheck source=../../server/firewall-gateway.sh
  source "$REPO/server/firewall-gateway.sh"
  # shellcheck source=../../server/dnsmasq/render.sh
  source "$REPO/server/dnsmasq/render.sh"
}

test_fw_pc_exam_ruleset() {
  load_rules
  assert_file_eq "$FIX/expected/fw-pc-exam.nft" "$(fwpc_render 10.10.10.1 142.250.1.10 142.250.1.11)"
  local empty
  empty="$(fwpc_render 10.10.10.1)"
  assert_not_contains "$empty" "elements" "no IPs = empty set (fail-closed)"
  assert_contains "$empty" 'log prefix "EXAMSHIELD-PC-DROP "'
}

test_fw_gateway_rulesets() {
  load_rules
  assert_file_eq "$FIX/expected/fw-gw-central-exam.nft" "$(fwgw_render exam central enp0s8 enp0s3 10.10.10.0/24 142.250.1.10)"
  assert_file_eq "$FIX/expected/fw-gw-central-normal.nft" "$(fwgw_render normal central enp0s8 enp0s3 10.10.10.0/24)"
  assert_file_eq "$FIX/expected/fw-gw-lan-exam.nft" "$(fwgw_render exam lan x x 192.168.1.0/24)"
  assert_not_contains "$(cat "$FIX/expected/fw-gw-central-normal.nft")" "chain forward" "normal mode forwards everything"
}

# Bug found in the Linux test: after "disallow A; allow B" site A still opened,
# because "ct state established accept" came before the allow-list check and the
# browser kept its old connection to A open. Now the allow-list is checked first.
test_fw_disallowed_site_stops_even_if_connection_is_open() {
  load_rules
  local pc gw
  pc="$(fwpc_render 10.10.10.1 1.2.3.4)"
  assert_not_contains "$pc" "established,related accept" "lab PC: no blanket accept for old connections"
  gw="$(fwgw_render exam central enp0s8 enp0s3 10.10.10.0/24 1.2.3.4)"
  # in the forward chain the lab drop must come BEFORE the established accept
  local drop_line est_line
  drop_line="$(grep -n 'iifname "enp0s8" drop' <<<"$gw" | cut -d: -f1)"
  est_line="$(grep -n 'ct state established' <<<"$gw" | cut -d: -f1)"
  (( drop_line < est_line )) || fail_test "gateway: lab drop must come before ct state established"
}

test_fw_apply_calls_nft() {
  load_rules
  write_server_conf
  load_config
  fwpc_apply 10.10.10.1 1.2.3.4
  assert_contains "$(cat "$MOCK_LOG")" "nft -f $ES_VAR/firewall-pc.nft"
  assert_contains "$(cat "$ES_VAR/firewall-pc.nft")" "elements = { 1.2.3.4 }"
  fwpc_set_ips 5.6.7.8 9.9.9.9
  assert_contains "$(cat "$ES_VAR/firewall-pc-ips.nft")" "add element inet examshield_pc allow4 { 5.6.7.8, 9.9.9.9 }"
}

test_dnsmasq_configs() {
  load_rules
  config_defaults
  LAB_NIC=enp0s8
  DNS_LOG=/var/log/examshield/dnsmasq.log
  assert_file_eq "$FIX/expected/dnsmasq-central-normal.conf" "$(dnsmasq_render normal)"
  assert_file_eq "$FIX/expected/dnsmasq-central-exam.conf" "$(dnsmasq_render exam docs.google.com gstatic.com portal.exam.lan)"
  NET_MODE=lan
  SERVER_IP=192.168.1.50
  assert_file_eq "$FIX/expected/dnsmasq-lan-exam.conf" "$(dnsmasq_render exam exam.example.com)"
  assert_not_contains "$(dnsmasq_render normal)" "dhcp-range" "LAN mode must never run DHCP"
}

test_netmask() {
  load_rules
  assert_eq 255.255.255.0 "$(prefix_to_netmask 24)"
  assert_eq 255.255.240.0 "$(prefix_to_netmask 20)"
  assert_eq 255.255.255.128 "$(prefix_to_netmask 25)"
}
