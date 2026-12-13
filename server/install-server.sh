#!/usr/bin/env bash
# =============================================================================
# server/install-server.sh - installs (and uninstalls) the TEACHER SERVER role.
# Sourced by ../examshield-install (uses its OPT_* variables and helpers).
#
# Steps: network mode -> packages -> program files -> config -> pairing key/code
#        -> (central: static lab IP, IP forwarding) -> web site + portal
#        -> dnsmasq (normal mode) -> firewall (normal) -> systemd units -> summary
# =============================================================================

NETPLAN_FILE="$ES_ROOT/etc/netplan/60-examshield.yaml"
SYSCTL_FILE="$ES_ROOT/etc/sysctl.d/99-examshield.conf"
NGINX_SITE="$ES_ROOT/etc/nginx/sites-available/examshield"
NGINX_LINK="$ES_ROOT/etc/nginx/sites-enabled/examshield"
NGINX_DEFAULT_LINK="$ES_ROOT/etc/nginx/sites-enabled/default"

# list_nics : network cards except loopback.
list_nics() {
  ip -o link show 2>/dev/null | awk -F': ' '{ print $2 }' | sed 's/@.*//' | grep -v '^lo$' || true
}

default_route_nic() {
  ip route show default 2>/dev/null | awk '{ print $5; exit }'
}

nic_ipv4() {
  ip -4 -o addr show dev "$1" 2>/dev/null | awk '{ print $4 }' | cut -d/ -f1 | head -1
}

# has_lab_nic : true if there is a second wired card that could be the lab card
# (not the internet card, not Wi-Fi, not a virtual bridge, cable not unplugged).
has_lab_nic() {
  local wan line nic
  wan="$(default_route_nic)"
  while read -r line; do
    [[ "$line" == *NO-CARRIER* ]] && continue
    nic="$(echo "$line" | awk -F': ' '{ print $2 }' | sed 's/@.*//')"
    case "$nic" in
      lo|"$wan"|wl*|docker*|virbr*|veth*|br-*|tun*|tap*) continue ;;
    esac
    return 0
  done < <(ip -o link show 2>/dev/null)
  return 1
}

# choose_network : sets NET_MODE, WAN_NIC, LAB_NIC, SERVER_IP, LAB_SUBNET
choose_network() {
  local mode="$OPT_MODE" nic def=1
  if [[ -z "$mode" ]]; then
    # No second wired card (Wi-Fi, or all PCs on the same router) -> suggest LAN mode.
    has_lab_nic || def=2
    echo "Network mode:"
    echo "  [1] central - this server is the lab's gateway (needs 2 network cards)"
    echo "  [2] lan     - all PCs are on the same router / Wi-Fi / university LAN (DNS only)"
    case "$(ask "Choose 1 or 2" "$def")" in
      2) mode="lan" ;;
      *) mode="central" ;;
    esac
  fi
  NET_MODE="$mode"
  WAN_NIC="${OPT_WAN_NIC:-$(default_route_nic)}"
  if [[ "$NET_MODE" == "central" ]]; then
    LAB_NIC="$OPT_LAB_NIC"
    if [[ -z "$LAB_NIC" ]]; then
      for nic in $(list_nics); do
        if [[ "$nic" != "$WAN_NIC" ]]; then LAB_NIC="$nic"; break; fi
      done
    fi
    echo "Internet card: ${WAN_NIC:-?}   Lab card: ${LAB_NIC:-?}"
    WAN_NIC="$(ask "Internet network card" "$WAN_NIC")"
    LAB_NIC="$(ask "Lab network card" "$LAB_NIC")"
    valid_nic "$WAN_NIC" || die "No internet network card found. Use --wan-nic."
    valid_nic "$LAB_NIC" || die "No second (lab) network card found. Use --lab-nic, or --mode lan."
    [[ "$WAN_NIC" != "$LAB_NIC" ]] || die "Internet and lab card must be different."
  else
    # LAN mode: we serve DNS on our normal address and change nothing else.
    LAB_NIC="$WAN_NIC"
    if ! is_dryrun; then
      SERVER_IP="$(nic_ipv4 "$WAN_NIC")"
      valid_ipv4 "$SERVER_IP" || die "Could not find this server's IP address."
      LAB_SUBNET="${SERVER_IP%.*}.0/24"
    fi
  fi
}

write_server_config() {
  ensure_config server
  set_config_value NET_MODE "$NET_MODE"
  set_config_value WAN_NIC "$WAN_NIC"
  set_config_value LAB_NIC "$LAB_NIC"
  set_config_value SERVER_IP "$SERVER_IP"
  set_config_value LAB_SUBNET "$LAB_SUBNET"
  if [[ -n "$OPT_LAB" ]]; then set_config_value LAB_NAME "$OPT_LAB"; fi
  if [[ -z "$PAIR_CODE" ]]; then
    PAIR_CODE="$(pair_new_code)"
  fi
  set_config_value PAIR_CODE "$PAIR_CODE"
}

setup_central_network() {
  # Static address on the lab card (netplan = Ubuntu's network config).
  write_file "$NETPLAN_FILE" 600 <<EOF
# ExamShield: static address on the lab network card
network:
  version: 2
  ethernets:
    $LAB_NIC:
      dhcp4: false
      addresses: [$SERVER_IP/${LAB_SUBNET#*/}]
EOF
  run_cmd netplan apply
  # Let the kernel forward packets between the two cards (router), also after reboot.
  echo "net.ipv4.ip_forward=1" | write_file "$SYSCTL_FILE" 644
  run_cmd sysctl -w net.ipv4.ip_forward=1
}

setup_web() {
  run_cmd mkdir -p "$ES_WWW/portal" "$ES_WWW/examshield/state" "$ES_WWW/examshield/report/latest"
  run_cmd cp "$SRC_DIR/server/portal/index.html" "$ES_WWW/portal/index.html"
  write_file "$NGINX_SITE" 644 <"$SRC_DIR/server/nginx/examshield.conf"
  run_cmd ln -sf ../sites-available/examshield "$NGINX_LINK"
  # Our site is the default one now (the Ubuntu default page is switched off).
  run_cmd rm -f "$NGINX_DEFAULT_LINK"
  run_cmd nginx -t
  run_cmd systemctl enable nginx
  run_cmd systemctl reload-or-restart nginx
}

# setup_spool : folders for exam answers. nginx (user www-data) writes into
# incoming/, the despooler (root) moves them to done/.
setup_spool() {
  run_cmd mkdir -p "$ES_SPOOL/incoming" "$ES_SPOOL/done"
  run_cmd chown www-data:www-data "$ES_SPOOL/incoming"
  run_cmd chmod 750 "$ES_SPOOL/incoming" "$ES_SPOOL/done"
  run_cmd systemctl enable --now fcgiwrap.socket
}

setup_dnsmasq() {
  # The DNS log is written by the dnsmasq user.
  run_cmd touch "$DNS_LOG"
  run_cmd chown dnsmasq:adm "$DNS_LOG" || true
  run_cmd chmod 640 "$DNS_LOG"
  dnsmasq_apply normal
  run_cmd systemctl enable dnsmasq
}

install_server() {
  # shellcheck source=dnsmasq/render.sh
  source "$SRC_DIR/server/dnsmasq/render.sh"
  # shellcheck source=firewall-gateway.sh
  source "$SRC_DIR/server/firewall-gateway.sh"
  # shellcheck source=pairing.sh
  source "$SRC_DIR/server/pairing.sh"
  load_config
  echo "== ExamShield: installing the TEACHER SERVER =="
  choose_network
  if [[ "$NET_MODE" == "central" ]]; then
    setup_central_network
  fi
  # Write our dnsmasq config BEFORE installing dnsmasq, so its first start
  # already avoids the systemd-resolved port-53 conflict.
  dnsmasq_render normal | write_file "$DNSMASQ_CONF" 644
  apt_install dnsmasq nginx nftables curl whiptail openssh-client fcgiwrap
  copy_program_files
  run_cmd ln -sf "/usr/local/lib/examshield/server/examctl" "$SBIN_DIR/examctl"
  run_cmd ln -sf "/usr/local/lib/examshield/server/examshield" "$SBIN_DIR/examshield"
  write_server_config
  set_state "$(get_state)"
  pair_ensure_key
  pair_publish "$PAIR_CODE"
  setup_web
  setup_spool
  pair_publish_join
  setup_dnsmasq
  fwgw_apply normal
  printf '%s\n' "normal" | write_file "$ES_WWW/examshield/state/mode" 644
  install_units "$SRC_DIR"/server/systemd/*
  run_cmd systemctl enable examshield-server.service
  run_cmd systemctl enable --now examshield-allowsync.timer
  run_cmd systemctl enable --now examshield-spoold.service
  log_to "$SERVER_LOG" "server installed (mode $NET_MODE)"
  cat <<EOF

=====================================================================
 ExamShield TEACHER SERVER installed  (version $ES_VERSION)
   Network mode : $NET_MODE
   Server IP    : $SERVER_IP   (lab side)
   Pairing code : $PAIR_CODE
   Demo portal  : http://$( [[ "$NET_MODE" == central ]] && echo "$PORTAL_HOST" || echo "$SERVER_IP/portal/" )
 Install every lab PC with ONE command (run it ON THE LAB PC):
   $(join_command)
 Or copy the same .run file to the lab PC and run:
   sudo bash examshield-$ES_VERSION.run --role client --server $SERVER_IP --code $PAIR_CODE
 Then:  sudo examctl discover   and   sudo examctl check
 Teacher menu:  sudo examshield
=====================================================================
EOF
}

uninstall_server() {
  # shellcheck source=dnsmasq/render.sh
  source "$SRC_DIR/server/dnsmasq/render.sh"
  # shellcheck source=firewall-gateway.sh
  source "$SRC_DIR/server/firewall-gateway.sh"
  echo "== ExamShield: removing the TEACHER SERVER =="
  run_cmd systemctl disable --now examshield-allowsync.timer examshield-server.service examshield-spoold.service || true
  run_cmd rm -f "$UNIT_DIR/examshield-allowsync.timer" "$UNIT_DIR/examshield-allowsync.service" \
    "$UNIT_DIR/examshield-server.service" "$UNIT_DIR/examshield-spoold.service"
  run_cmd systemctl daemon-reload
  # Firewall + NAT rules
  fwgw_remove
  # DNS / DHCP
  run_cmd rm -f "$DNSMASQ_CONF"
  run_cmd systemctl disable --now dnsmasq || true
  # Web site: give the Ubuntu default page back
  run_cmd rm -f "$NGINX_LINK" "$NGINX_SITE"
  if [[ -f "$ES_ROOT/etc/nginx/sites-available/default" ]]; then
    run_cmd ln -sf ../sites-available/default "$NGINX_DEFAULT_LINK"
  fi
  run_cmd systemctl reload-or-restart nginx || true
  run_cmd rm -rf "$ES_WWW"
  # Network: static lab address + forwarding
  if [[ -f "$NETPLAN_FILE" ]]; then
    run_cmd rm -f "$NETPLAN_FILE"
    run_cmd netplan apply
  fi
  run_cmd rm -f "$SYSCTL_FILE"
  run_cmd sysctl -w net.ipv4.ip_forward=0
  # Program files and commands (config is kept as a backup copy)
  run_cmd rm -f "$SBIN_DIR/examctl" "$SBIN_DIR/examshield"
  run_cmd rm -rf "$INSTALL_DIR"
  run_cmd mv "$ES_ETC" "$ES_ETC.removed-$(date +%Y%m%d%H%M%S)"
  echo "Done. Kept: reports in $ES_VAR, logs in $ES_LOG, old config in $ES_ETC.removed-*"
}
