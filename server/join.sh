#!/usr/bin/env bash
# =============================================================================
# server/join.sh - ONE-LINE installer for a LAB PC, served by the teacher server.
#
# The server fills in its own address and publishes this file at
#     http://<server>/examshield/join.sh
# On each lab PC the lab admin runs ONE command (no pen drive needed):
#     wget -nv -O- http://<server>/examshield/join.sh | sudo bash -s <pairing-code>
# It downloads the ExamShield package from the server and runs the normal
# installer as a lab PC (examshield-install --role client ...).
# =============================================================================
set -euo pipefail

SERVER="@SERVER@"
VERSION="@VERSION@"
WORK_DIR=""

# fetch <url> <file> : download with wget (installed on Ubuntu and Mint) or curl.
fetch() {
  if command -v wget >/dev/null 2>&1; then
    wget -q -O "$2" "$1"
  else
    curl -fsS -o "$2" "$1"
  fi
}

main() {
  local code="${1:-}"
  if [[ ! "$code" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then
    echo "Usage: wget -nv -O- http://$SERVER/examshield/join.sh | sudo bash -s <pairing-code>" >&2
    echo "The pairing code looks like 4829-13 (see it on the server: sudo examctl pair-code)." >&2
    exit 1
  fi
  if [[ "$EUID" -ne 0 ]]; then
    echo "Run it with sudo:  ... | sudo bash -s $code" >&2
    exit 1
  fi
  WORK_DIR="$(mktemp -d)"
  trap 'rm -rf "$WORK_DIR"' EXIT
  echo "Downloading ExamShield $VERSION from $SERVER ..."
  if ! fetch "http://$SERVER/examshield/pkg/examshield.tar.gz" "$WORK_DIR/examshield.tar.gz"; then
    echo "Cannot download from $SERVER. Is the server on and on the same network?" >&2
    exit 1
  fi
  # The package is the server's /usr/local/lib/examshield folder.
  tar -xzf "$WORK_DIR/examshield.tar.gz" -C "$WORK_DIR"
  # </dev/null: the installer must not read the rest of this script from the pipe.
  bash "$WORK_DIR/examshield/examshield-install" --role client --server "$SERVER" --code "$code" --yes </dev/null
}

# Everything is inside main, so bash reads the whole file before it runs anything.
main "$@"
