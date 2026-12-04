#!/usr/bin/env bash
# =============================================================================
# ExamShield @VERSION@ - ONE-FILE installer (self-extracting).
#
#   sudo bash examshield-@VERSION@.run                   menu: Teacher Server or Lab PC
#   sudo bash examshield-@VERSION@.run --role server --mode central --lab 504
#   sudo bash examshield-@VERSION@.run --role client --server 10.10.10.1 --code 4829-13
#   sudo bash examshield-@VERSION@.run --uninstall
#   bash examshield-@VERSION@.run --extract <folder>     only unpack, no install
#   bash examshield-@VERSION@.run --dry-run ...          only show what would be done
#
# How it works: the whole program (a .tar.gz) is stored as text (base64) at the
# end of this file. This script checks its SHA-256 checksum, unpacks it to
# /usr/local/src/examshield-@VERSION@ (docs and tests stay there), and then runs
# the normal installer "examshield-install" with the same options.
# =============================================================================
set -euo pipefail

VERSION="@VERSION@"
PAYLOAD_SHA256="@SHA256@"
SELF="$(readlink -f "$0")"

# payload : print the base64 text that starts after the marker line.
payload() {
  local start
  start="$(awk '/^__EXAMSHIELD_PAYLOAD__$/ { print NR + 1; exit }' "$SELF")"
  # tr removes Windows line endings, in case the file was opened on Windows.
  tail -n +"$start" "$SELF" | tr -d '\r'
}

# unpack <folder> : check the checksum, then unpack the program into <folder>.
unpack() {
  local dest="$1" sum
  sum="$(payload | sha256sum | awk '{ print $1 }')"
  if [[ "$sum" != "$PAYLOAD_SHA256" ]]; then
    echo "ERROR: this file is damaged (checksum mismatch). Copy it again." >&2
    exit 1
  fi
  mkdir -p "$dest"
  # --no-same-owner: files belong to the user who unpacks (root), not to the
  # Windows user who built the archive.
  payload | base64 -d | tar -xzf - -C "$dest" --strip-components=1 --no-same-owner
}

case "${1:-}" in
  -h|--help)
    sed -n '2,16p' "$SELF" | sed 's/^# \{0,1\}//'
    exit 0 ;;
  --extract)
    [[ -n "${2:-}" ]] || { echo "Usage: bash $0 --extract <folder>" >&2; exit 1; }
    unpack "$2"
    echo "ExamShield $VERSION unpacked to $2"
    exit 0 ;;
esac

DRYRUN=0
for arg in "$@"; do
  if [[ "$arg" == "--dry-run" ]]; then DRYRUN=1; fi
done

if (( DRYRUN == 1 )); then
  DEST="$(mktemp -d)"
else
  if [[ "$(id -u)" != "0" ]]; then
    echo "Please run as root: sudo bash $0 $*" >&2
    exit 1
  fi
  DEST="/usr/local/src/examshield-$VERSION"
  rm -rf "$DEST"
fi
unpack "$DEST"
echo "ExamShield $VERSION unpacked to $DEST"
bash "$DEST/examshield-install" "$@"
# Stop here: everything below the marker is the program, not commands.
exit 0
