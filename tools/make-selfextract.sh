#!/usr/bin/env bash
# =============================================================================
# tools/make-selfextract.sh <program.tar.gz> <output.run> <version>
#
# Builds the ONE-FILE installer: tools/selfextract-header.sh + a marker line +
# the .tar.gz as base64 text. Base64 is plain text, so the file survives copying
# by USB stick, e-mail or shared folders.
# =============================================================================
set -euo pipefail
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || $# -ne 3 ]]; then
  sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi
TARBALL="$1"
OUT="$2"
VERSION="$3"
HEADER="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/selfextract-header.sh"
[[ -f "$TARBALL" ]] || { echo "No such file: $TARBALL" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9A-Za-z.-]+$ ]] || { echo "Bad version: $VERSION" >&2; exit 1; }

B64="$(mktemp)"
trap 'rm -f "$B64"' EXIT
# 1. the program as base64 text (76 characters per line)
base64 -w 76 "$TARBALL" >"$B64"
# 2. its checksum, so the installer can detect a damaged copy
SUM="$(sha256sum <"$B64" | awk '{ print $1 }')"
# 3. header (with version + checksum filled in) + marker + payload
{
  sed -e "s/@VERSION@/$VERSION/g" -e "s/@SHA256@/$SUM/" "$HEADER"
  echo "__EXAMSHIELD_PAYLOAD__"
  cat "$B64"
} >"$OUT"
chmod 755 "$OUT"
echo "One-file installer: $OUT"
