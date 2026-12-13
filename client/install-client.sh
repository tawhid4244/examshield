#!/usr/bin/env bash
# =============================================================================
# client/install-client.sh - installs (and uninstalls) the LAB PC role.
# Sourced by ../examshield-install (uses its OPT_* variables and helpers).
#
# Steps: server address + pairing code -> download the server's public key
#        -> user examadmin (key-only SSH) -> restricted sudoers rule
#        -> student account policy (no sudo) -> agent + systemd units -> summary
# =============================================================================

SUDOERS_FILE="$ES_ROOT/etc/sudoers.d/examshield"

# download_server_key <server> <code> : print the server's public key, or stop.
download_server_key() {
  local server="$1" code="$2" tmp http
  if is_dryrun; then
    echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDRYRUNONLYDRYRUNONLYDRYRUNONLYDRYRUNONLYDRY examshield-server"
    return 0
  fi
  tmp="$(mktemp)"
  http="$(curl -s -m 10 -o "$tmp" -w '%{http_code}' "http://$server/examshield/pair/$code/server.pub" || true)"
  case "$http" in
    200) ;;
    404) rm -f "$tmp"; die "Wrong pairing code '$code'. Check it on the server with: sudo examctl pair-code" ;;
    000) rm -f "$tmp"; die "Cannot reach the server at $server. Check the network cable/adapter and the address." ;;
    *)   rm -f "$tmp"; die "Server answered HTTP $http. Is ExamShield installed on $server?" ;;
  esac
  grep -qE '^ssh-ed25519 [A-Za-z0-9+/=]+ ' "$tmp" || { rm -f "$tmp"; die "The server sent something that is not an SSH key."; }
  head -1 "$tmp"
  rm -f "$tmp"
}

# sudoers_line : examadmin may run ONLY the agent as root, nothing else.
sudoers_line() {
  echo "$ADMIN_USER ALL=(root) NOPASSWD: $ES_AGENT_PATH"
}

setup_examadmin() {
  local key="$1" server="$2" home="$ES_ROOT/home/$ADMIN_USER" tmp
  if ! id "$ADMIN_USER" >/dev/null 2>&1; then
    run_cmd useradd -m -s /bin/bash -c "ExamShield remote admin" "$ADMIN_USER"
  fi
  # "*" = no password works at all: only the server's key can log in.
  run_cmd usermod -p '*' "$ADMIN_USER"
  run_cmd usermod -U -e "" "$ADMIN_USER" || true
  run_cmd mkdir -p "$home/.ssh"
  # from="<server>" = the key is accepted only from the server's address.
  printf 'from="%s",no-port-forwarding,no-agent-forwarding,no-X11-forwarding %s\n' "$server" "$key" \
    | write_file "$home/.ssh/authorized_keys" 600
  run_cmd chmod 700 "$home/.ssh"
  run_cmd chown -R "$ADMIN_USER:$ADMIN_USER" "$home/.ssh"
  # Restricted sudo rule, checked with visudo before it is installed.
  tmp="$(mktemp)"
  {
    echo "# ExamShield: the server's admin user may run ONLY the ExamShield agent as root."
    sudoers_line
  } >"$tmp"
  run_cmd visudo -cf "$tmp"
  write_file "$SUDOERS_FILE" 440 <"$tmp"
  rm -f "$tmp"
}

# ensure_student : the student account exists and is NOT in sudo/admin/wheel.
ensure_student() {
  local group
  if [[ -n "${SUDO_USER:-}" && "${SUDO_USER:-}" == "$STUDENT_USER" ]]; then
    die "You are logged in as '$STUDENT_USER'. Install as the lab admin user, not as the student."
  fi
  if ! id "$STUDENT_USER" >/dev/null 2>&1; then
    run_cmd useradd -m -s /bin/bash -c "Exam student" "$STUDENT_USER"
    echo "$STUDENT_USER:$STUDENT_PASSWORD" | run_cmd chpasswd
    warn "Created user '$STUDENT_USER' with password '$STUDENT_PASSWORD'. Change it: sudo passwd $STUDENT_USER"
  fi
  for group in sudo admin wheel; do
    if id -nG "$STUDENT_USER" 2>/dev/null | tr ' ' '\n' | grep -qx "$group"; then
      run_cmd gpasswd -d "$STUDENT_USER" "$group"
    fi
  done
}

install_client() {
  local server="$OPT_SERVER" code="$OPT_CODE" gw key name ip
  load_config
  echo "== ExamShield: installing a LAB PC =="
  gw="$(ip route show default 2>/dev/null | awk '{ print $3; exit }')"
  if [[ -z "$server" ]]; then
    server="$(ask "ExamShield server address" "${gw:-10.10.10.1}")"
  fi
  valid_ipv4 "$server" || die "Server address must be an IPv4 address."
  if [[ -z "$code" ]]; then
    (( OPT_YES == 0 )) || die "--yes needs --code"
    code="$(ask "Pairing code (shown on the server)" "")"
  fi
  valid_pair_code "$code" || die "The pairing code looks like 4829-13."
  # curl is needed for the key download (Ubuntu desktop does not always have it).
  command -v curl >/dev/null 2>&1 || apt_install curl
  key="$(download_server_key "$server" "$code")"
  echo "Server key received."
  apt_install nftables curl openssh-server bind9-dnsutils
  copy_program_files
  run_cmd ln -sf "/usr/local/lib/examshield/client/examshield-agent" "$SBIN_DIR/examshield-agent"
  ensure_config client
  set_config_value SERVER_IP "$server"
  name="$(hostname)"
  set_config_value PC_NAME "$name"
  if [[ -n "${SUDO_USER:-}" && "${SUDO_USER:-}" != "root" ]]; then
    set_config_value LOCAL_ADMINS "$SUDO_USER"
  fi
  SERVER_IP="$server"
  setup_examadmin "$key" "$server"
  ensure_student
  set_state normal
  install_units "$SRC_DIR"/client/systemd/*
  run_cmd systemctl enable examshield-repair.service
  run_cmd systemctl enable --now examshield-repair.timer
  run_cmd systemctl enable --now ssh
  log_to "$AGENT_LOG" "lab PC installed (server $server)"
  ip="$(ip -4 -o route get "$server" 2>/dev/null | grep -oE 'src [0-9.]+' | awk '{ print $2 }' || true)"
  cat <<EOF

=====================================================================
 ExamShield LAB PC installed  (version $ES_VERSION)
   PC name : $name
   PC IP   : ${ip:-unknown}
   Server  : $server
 On the server run:   sudo examctl discover
               or:    sudo examctl add $name ${ip:-<ip>}
 Emergency unlock on this PC:   sudo examshield-agent unlock
=====================================================================
EOF
}

uninstall_client() {
  echo "== ExamShield: removing this LAB PC =="
  # 1. Unlock everything first (firewall, USB, DNS, app blocker).
  if [[ -x "$SBIN_DIR/examshield-agent" ]]; then
    run_cmd "$SBIN_DIR/examshield-agent" unlock || true
  fi
  run_cmd systemctl disable --now examshield-repair.timer examshield-repair.service examshield-appblock.service || true
  run_cmd rm -f "$UNIT_DIR/examshield-repair.timer" "$UNIT_DIR/examshield-repair.service" \
    "$UNIT_DIR/examshield-appblock.service"
  run_cmd systemctl daemon-reload
  run_cmd rm -f "$SUDOERS_FILE" "$ES_ROOT/etc/modprobe.d/examshield.conf" \
    "$ES_ROOT/etc/udev/rules.d/99-examshield-usb.rules"
  # 2. The examadmin user: removed, or kept but disabled.
  if (( OPT_REMOVE_USERS == 1 )); then
    run_cmd userdel -r "$ADMIN_USER" || true
  else
    run_cmd usermod -L -e 1 "$ADMIN_USER" || true
    run_cmd rm -f "$ES_ROOT/home/$ADMIN_USER/.ssh/authorized_keys"
  fi
  # 3. Program files (config kept as a backup copy). The student user is kept.
  run_cmd rm -f "$SBIN_DIR/examshield-agent"
  run_cmd rm -rf "$INSTALL_DIR"
  run_cmd mv "$ES_ETC" "$ES_ETC.removed-$(date +%Y%m%d%H%M%S)"
  echo "Done. Kept: user '$STUDENT_USER', logs in $ES_LOG."
}
