#!/bin/bash
# Build from source and install to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
pkill -x Brooklyn || true
rm -rf /Applications/Brooklyn.app
cp -R build/Brooklyn.app /Applications/
open /Applications/Brooklyn.app
echo "Installed. Look for the moon icon in your menu bar."
