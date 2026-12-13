#!/usr/bin/env bash
# =============================================================================
# server/firewall-gateway.sh - the TEACHER SERVER's firewall (nftables).
#
# ALL server firewall code is in this one file (easy to swap for iptables).
#
# Table "inet examshield" contains:
#   set allow4      IPs of allowed exam websites. dnsmasq adds new IPs here by
#                   itself (option nftset=) every time a lab PC looks up an
#                   allowed domain.
#   central mode:
#     postrouting   NAT (masquerade): lab PCs reach the internet through the server
#     forward       EXAM mode only: lab -> allow4 on TCP 80/443 is allowed,
#                   everything else from the lab is logged (EXAMSHIELD-DROP) and dropped
#   lan mode:       only the set (the lab PCs' own firewalls do the blocking)
#
# INPUT is never restricted, so DNS/DHCP/HTTP from the lab and SSH always work.
#
# Used as a library by examctl, or alone:
#   firewall-gateway.sh render <normal|exam> [ip...]
#   firewall-gateway.sh normal | exam | status
# =============================================================================

FWGW_TABLE="examshield"

# fwgw_render <normal|exam> <central|lan> <lab-nic> <wan-nic> <lab-subnet> [ip...]
fwgw_render() {
  local mode="$1" netmode="$2" lab="$3" wan="$4" subnet="$5"
  shift 5
  cat <<EOF
# ExamShield server firewall - mode: $mode, network: $netmode. Generated - do not edit.
table inet $FWGW_TABLE
delete table inet $FWGW_TABLE
table inet $FWGW_TABLE {
  # IPs of allowed exam websites (dnsmasq adds more automatically)
  set allow4 {
    type ipv4_addr
EOF
  if (( $# > 0 )); then
    printf '    elements = { %s }\n' "$(join_by ', ' "$@")"
  fi
  echo "  }"
  if [[ "$netmode" == "central" ]]; then
    cat <<EOF

  # NAT: lab PCs use the server's internet connection
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    ip saddr $subnet oifname "$wan" masquerade
  }
EOF
    if [[ "$mode" == "exam" ]]; then
      cat <<EOF

  # EXAM MODE: what the lab may reach through the server
  chain forward {
    type filter hook forward priority 0; policy accept;
    # web only to the allowed exam websites. Checked for EVERY packet (also old
    # open connections), so a site removed with "examctl disallow" stops at once.
    iifname "$lab" ip daddr @allow4 tcp dport { 80, 443 } accept
    # everything else from the lab: log (max 20 lines/s) and drop
    iifname "$lab" limit rate 20/second burst 50 packets log prefix "EXAMSHIELD-DROP "
    iifname "$lab" drop
    # replies coming back from the allowed websites
    ct state established,related accept
  }
EOF
    fi
  fi
  echo "}"
}

# fwgw_apply <normal|exam> [ip...] : load the rules (uses config values).
fwgw_apply() {
  local mode="$1" file="$ES_VAR/firewall-gateway.nft"
  shift
  fwgw_render "$mode" "$NET_MODE" "$LAB_NIC" "$WAN_NIC" "$LAB_SUBNET" "$@" | write_file "$file" 600
  run_cmd nft -f "$file"
}

# fwgw_add_ips [ip...] : add IPs to the allow set without touching anything else.
fwgw_add_ips() {
  (( $# > 0 )) || return 0
  run_cmd nft add element inet "$FWGW_TABLE" allow4 "{ $(join_by ', ' "$@") }"
}

# fwgw_list_ips : print the IPs currently in the allow set.
fwgw_list_ips() {
  nft list set inet "$FWGW_TABLE" allow4 2>/dev/null \
    | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | sort -u || true
}

fwgw_remove() {
  if nft list table inet "$FWGW_TABLE" >/dev/null 2>&1; then
    run_cmd nft delete table inet "$FWGW_TABLE"
  fi
}

fwgw_status() {
  if nft list chain inet "$FWGW_TABLE" forward >/dev/null 2>&1; then
    echo exam
  elif nft list table inet "$FWGW_TABLE" >/dev/null 2>&1; then
    echo normal
  else
    echo missing
  fi
}

fwgw_main() {
  case "${1:-}" in
    render) shift; local m="${1:-normal}"; shift || true
            fwgw_render "$m" "$NET_MODE" "$LAB_NIC" "$WAN_NIC" "$LAB_SUBNET" "$@" ;;
    normal|exam) fwgw_apply "$1" ;;
    status) fwgw_status ;;
    *) sed -n '2,23p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  source "$(dirname "$(readlink -f "$0")")/../common/lib.sh"
  load_config
  fwgw_main "$@"
fi
