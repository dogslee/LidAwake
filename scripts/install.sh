#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-/Applications}"

"$ROOT/scripts/build.sh"

rm -rf "$DEST/LidAwake.app"
ditto "$ROOT/build/LidAwake.app" "$DEST/LidAwake.app"

echo "Installed: $DEST/LidAwake.app"
