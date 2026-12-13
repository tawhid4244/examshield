#!/usr/bin/env bash
# =============================================================================
# tools/make-release.sh - build dist/examshield-<version>.tar.gz + .zip + .run + SHA256SUMS
# (.run = the one-file self-extracting installer, see tools/make-selfextract.sh)
# Only files tracked by git (or the project folder without tests/tmp, dist, .git).
# All files keep LF line endings (.gitattributes). The installer sets the
# executable bits again on Linux, because zip on Windows can lose them.
# =============================================================================
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; fi
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="$(tr -d '\r\n' <VERSION)"
NAME="examshield-$VERSION"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p dist "$STAGE/$NAME"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git ls-files --cached --others --exclude-standard | while read -r f; do
    [[ -f "$f" ]] || continue
    [[ "$f" == install/*.run ]] && continue   # never pack an old installer into the new one
    mkdir -p "$STAGE/$NAME/$(dirname "$f")"
    cp -p "$f" "$STAGE/$NAME/$f"
  done
else
  tar --exclude=./dist --exclude=./install --exclude=./tests/tmp --exclude=./.git -cf - . | tar -xf - -C "$STAGE/$NAME"
fi
# Executable bits inside the archive.
for f in examshield-install server/examctl server/examshield client/examshield-agent; do
  chmod 755 "$STAGE/$NAME/$f"
done
find "$STAGE/$NAME" -name '*.sh' -exec chmod 755 {} +
chmod 755 "$STAGE/$NAME"/tests/mocks/*

rm -f "dist/$NAME.tar.gz" "dist/$NAME.zip" "dist/$NAME.run"
tar -C "$STAGE" -czf "dist/$NAME.tar.gz" "$NAME"
# The ONE-FILE installer: copy only this file to a Linux PC and run it.
bash tools/make-selfextract.sh "dist/$NAME.tar.gz" "dist/$NAME.run" "$VERSION"
# zip: "zip" on Linux, or Windows' own tar.exe (bsdtar) which can write zip files.
if command -v zip >/dev/null 2>&1; then
  ( cd "$STAGE" && zip -qr "$ROOT/dist/$NAME.zip" "$NAME" )
elif [[ -x /c/Windows/System32/tar.exe ]]; then
  ( cd "$STAGE" && /c/Windows/System32/tar.exe -a -cf "$(cygpath -w "$ROOT/dist/$NAME.zip")" "$NAME" )
else
  echo "NOTE: no zip tool found - only the .tar.gz was built."
fi
( cd dist && sha256sum "$NAME".* >SHA256SUMS )
echo "Release: $(ls dist/"$NAME".* | paste -sd' ' -)"
cat dist/SHA256SUMS
