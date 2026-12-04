#!/usr/bin/env bash
# =============================================================================
# server/dnsmasq/render.sh - builds /etc/dnsmasq.d/examshield.conf
#
# dnsmasq is a small DNS + DHCP server.
#   NORMAL mode: answer/forward every DNS question (+ DHCP in central mode).
#   EXAM mode:   answer ONLY the allowed domains (and their subdomains);
#                every other name gets NXDOMAIN ("does not exist").
#                IPs of allowed domains are put into the firewall set
#                "inet examshield allow4" automatically (nftset=).
# Every query is logged (log-queries) for the report.
#
# systemd-resolved conflict: Ubuntu's resolved listens on 127.0.0.53:53.
# We use bind-interfaces + only the lab interface (central) or the server's
# LAN address (lan), so both run side by side and the server's own DNS keeps working.
# =============================================================================

DNSMASQ_CONF="${DNSMASQ_CONF:-$ES_ROOT/etc/dnsmasq.d/examshield.conf}"

# prefix_to_netmask 24 -> 255.255.255.0
prefix_to_netmask() {
  local prefix="$1" mask="" i bits
  for i in 1 2 3 4; do
    if (( prefix >= 8 )); then bits=255; prefix=$(( prefix - 8 ))
    else bits=$(( 256 - 2 ** (8 - prefix) )); prefix=0
    fi
    mask="$mask${mask:+.}$bits"
  done
  echo "$mask"
}

# dnsmasq_render <normal|exam> [allowed-domain...]  (uses config values)
dnsmasq_render() {
  local mode="$1" d
  shift
  echo "# ExamShield dnsmasq configuration - mode: $mode. Generated - do not edit."
  echo ""
  echo "# Listen only on the lab side (never on 127.0.0.53, so systemd-resolved keeps working)"
  if [[ "$NET_MODE" == "central" ]]; then
    echo "interface=$LAB_NIC"
  else
    echo "listen-address=$SERVER_IP"
  fi
  echo "bind-interfaces"
  echo "domain-needed"
  echo "bogus-priv"
  echo ""
  echo "# Upstream DNS servers (where normal questions are forwarded)"
  if [[ -n "$UPSTREAM_DNS" ]]; then
    echo "no-resolv"
    for d in $UPSTREAM_DNS; do
      echo "server=$d"
    done
  else
    echo "resolv-file=/run/systemd/resolve/resolv.conf"
  fi
  echo ""
  echo "# Local names"
  echo "domain=$DOMAIN"
  echo "local=/$DOMAIN/"
  echo "address=/$PORTAL_HOST/$SERVER_IP"
  echo ""
  echo "# Log every DNS question (used by 'examctl report')"
  echo "log-queries"
  echo "log-facility=$DNS_LOG"
  if [[ "$NET_MODE" == "central" ]]; then
    echo ""
    echo "# DHCP for the lab network only (central mode)"
    echo "dhcp-range=$DHCP_START,$DHCP_END,$(prefix_to_netmask "${LAB_SUBNET#*/}"),$DHCP_LEASE"
    echo "dhcp-option=option:router,$SERVER_IP"
    echo "dhcp-option=option:dns-server,$SERVER_IP"
    echo "dhcp-authoritative"
  fi
  if [[ "$mode" == "exam" ]]; then
    echo ""
    echo "# ===== EXAM MODE: whitelist ====="
    echo "# Allowed domains are forwarded to the normal DNS servers (#) and their"
    echo "# answers are added to the firewall allow set."
    for d in "$@"; do
      # Local names (portal.exam.lan) are answered above; no forwarding needed.
      if [[ "$d" == "$DOMAIN" || "$d" == *".$DOMAIN" ]]; then
        continue
      fi
      echo "server=/$d/#"
      echo "nftset=/$d/4#inet#examshield#allow4"
    done
    echo "# Every other name: NXDOMAIN (does not exist)"
    echo "address=/#/"
  fi
}

# dnsmasq_apply <normal|exam> [domain...] : write the config and restart dnsmasq.
dnsmasq_apply() {
  dnsmasq_render "$@" | write_file "$DNSMASQ_CONF" 644
  run_cmd systemctl restart dnsmasq
}
