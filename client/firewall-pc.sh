#!/usr/bin/env bash
# =============================================================================
# client/firewall-pc.sh - the lab PC's OWN firewall (nftables), used in exam mode.
#
# ALL firewall code for the lab PC is in this one file, so it can be swapped
# (for example to iptables + ipset) without touching anything else.
#
# Exam mode rules for traffic LEAVING the PC (hook "output"):
#   allow: loopback, everything to the ExamShield server,
#          DHCP renewals, HTTP/HTTPS to the allowed exam-site IPs (set "allow4")
#   drop + log (prefix EXAMSHIELD-PC-DROP): everything else
#          (Google DNS 8.8.8.8, direct IPs, VPNs, DNS-over-HTTPS, IPv6 ...)
#
# Used as a library by examshield-agent, or alone:
#   firewall-pc.sh render <server-ip> [ip...]   print the ruleset
#   firewall-pc.sh exam <server-ip> [ip...]     apply it
#   firewall-pc.sh normal                       remove it
#   firewall-pc.sh status                       ok | missing
# =============================================================================

FWPC_TABLE="examshield_pc"

# fwpc_render <server-ip> [allowed-ip...] : print the nftables ruleset as text.
fwpc_render() {
  local server="$1"
  shift
  cat <<EOF
# ExamShield lab PC firewall (exam mode). Generated - do not edit.
# "table + delete table + table" replaces the old rules in one atomic step.
table inet $FWPC_TABLE
delete table inet $FWPC_TABLE
table inet $FWPC_TABLE {
  # IPv4 addresses of the allowed exam websites (refreshed from the server every 30 s)
  set allow4 {
    type ipv4_addr
EOF
  if (( $# > 0 )); then
    printf '    elements = { %s }\n' "$(join_by ', ' "$@")"
  fi
  cat <<EOF
  }

  chain output {
    type filter hook output priority 0; policy accept;
    # 1. the computer may always talk to itself
    oifname "lo" accept
    # 2. everything to the ExamShield server (DNS, exam portal, SSH replies)
    ip daddr $server accept
    # 3. DHCP lease renewal
    udp dport { 67, 68 } accept
    # 4. web (HTTP/HTTPS) only to the allowed exam websites.
    #    No "ct state established" rule: EVERY packet is checked, so a site removed
    #    with "examctl disallow" stops at once, even in a tab that is already open.
    ip daddr @allow4 tcp dport { 80, 443 } accept
    # 5. everything else is logged (max 20 lines/s) and dropped
    limit rate 20/second burst 50 packets log prefix "EXAMSHIELD-PC-DROP "
    drop
  }
}
EOF
}

# fwpc_apply <server-ip> [ip...] : load the exam rules into the kernel.
fwpc_apply() {
  local file="$ES_VAR/firewall-pc.nft"
  fwpc_render "$@" | write_file "$file" 600
  run_cmd nft -f "$file"
}

# fwpc_remove : delete our table (normal mode = no ExamShield rules at all).
fwpc_remove() {
  if fwpc_is_active; then
    run_cmd nft delete table inet "$FWPC_TABLE"
  fi
}

# fwpc_is_active : true if our table is loaded.
fwpc_is_active() {
  nft list table inet "$FWPC_TABLE" >/dev/null 2>&1
}

# fwpc_set_ips [ip...] : replace the allowed IPs (one atomic nft step).
fwpc_set_ips() {
  local file="$ES_VAR/firewall-pc-ips.nft"
  {
    echo "flush set inet $FWPC_TABLE allow4"
    if (( $# > 0 )); then
      echo "add element inet $FWPC_TABLE allow4 { $(join_by ', ' "$@") }"
    fi
  } | write_file "$file" 600
  run_cmd nft -f "$file"
}

fwpc_main() {
  case "${1:-}" in
    render) shift; fwpc_render "$@" ;;
    exam)   shift; fwpc_apply "$@" ;;
    normal) fwpc_remove ;;
    status) if fwpc_is_active; then echo ok; else echo missing; fi ;;
    *)      sed -n '2,21p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  source "$(dirname "$(readlink -f "$0")")/../common/lib.sh"
  load_config
  fwpc_main "$@"
fi
