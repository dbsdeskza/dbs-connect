#!/bin/bash
# Builds one DBS Connect role for macOS.
# Usage, from the dbs-connect folder on a Mac:
#   ./build-macos.sh end-user
#   ./build-macos.sh technician
# Run once on an Intel Mac (x86_64) and once on Apple Silicon (arm64),
# or cross-build by setting MAC_ARCH=x86_64 or MAC_ARCH=arm64.
# Prerequisites are listed in BUILD.md. This script does not install them.
set -euo pipefail
ROLE="${1:-end-user}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
CLIENT="$(dirname "$ROOT")"
case "$ROLE" in
  end-user) FEATURE="dbs-connect-end-user"; APP="DBS Connect" ;;
  technician) FEATURE="dbs-connect-technician"; APP="DBS Connect Technician" ;;
  *) echo "role must be end-user or technician"; exit 1 ;;
esac
ARCH="${MAC_ARCH:-$(uname -m)}"
for tool in cargo flutter python3; do
  command -v "$tool" >/dev/null || { echo "$tool is not installed. See BUILD.md."; exit 1; }
done
: "${VCPKG_ROOT:?VCPKG_ROOT is not set. See BUILD.md.}"

python3 "$ROOT/apply_branding.py" "$ROLE"
cd "$CLIENT"
MACOSX_DEPLOYMENT_TARGET=10.14 cargo build --locked --features "flutter,$FEATURE" --release
cd flutter
FLUTTER_XCODE_ARCHS="$ARCH" FLUTTER_XCODE_ONLY_ACTIVE_ARCH=YES flutter build macos --release
OUT="$ROOT/output/macos-$ARCH-$ROLE"
rm -rf "$OUT"
mkdir -p "$OUT"
cp -R "build/macos/Build/Products/Release/$APP.app" "$OUT/"
echo "Built $APP ($ROLE, $ARCH) into $OUT"
