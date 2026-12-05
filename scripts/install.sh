#!/bin/bash
# Build from source and install to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
pkill -x bruklin || true
rm -rf "/Applications/brüklin.app"
cp -R "build/brüklin.app" /Applications/
open "/Applications/brüklin.app"
echo "Installed. Look for the moon icon in your menu bar."
