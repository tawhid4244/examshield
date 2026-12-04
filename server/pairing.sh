#!/usr/bin/env bash
# =============================================================================
# server/pairing.sh - pairing between the teacher server and the lab PCs.
#
# 1. The server makes an SSH key pair (private key stays in /etc/examshield/ssh).
# 2. The server makes a random pairing code, e.g. 4829-13.
# 3. The PUBLIC key is published at
#       http://<server>/examshield/pair/<code>/server.pub
#    A lab PC that knows the code downloads it and trusts only this key
#    (wrong code -> HTTP 404 -> the lab PC installer stops with a clear error).
#
# Limitation (prototype): plain HTTP on a trusted lab network. Someone on the
# same network who knows the code could see the PUBLIC key - this is harmless,
# a public key gives no access. Nobody can push a fake key to the server.
# =============================================================================

# pair_new_code : print a random code "NNNN-NN" (from the kernel's random source).
pair_new_code() {
  local digits
  digits="$(od -An -N8 -tu8 /dev/urandom | tr -dc '0-9')"
  digits="${digits}000000"
  printf '%s-%s\n' "${digits:0:4}" "${digits:4:2}"
}

# pair_ensure_key : create the server's SSH key pair once (never overwritten).
pair_ensure_key() {
  if [[ -f "$SSH_KEY" ]]; then
    return 0
  fi
  run_cmd mkdir -p "$(dirname "$SSH_KEY")"
  run_cmd chmod 700 "$(dirname "$SSH_KEY")"
  run_cmd ssh-keygen -q -t ed25519 -N "" -C "examshield-server" -f "$SSH_KEY"
}

# pair_publish <code> : put server.pub under the code folder (and remove old codes).
pair_publish() {
  local code="$1" dir="$ES_WWW/examshield/pair"
  valid_pair_code "$code" || die "Bad pairing code: $code"
  run_cmd rm -rf "$dir"
  run_cmd mkdir -p "$dir/$code"
  run_cmd cp "$SSH_KEY.pub" "$dir/$code/server.pub"
  run_cmd chmod 644 "$dir/$code/server.pub"
}
