#!/bin/bash
# Quits Brooklyn, restores normal sleep, and removes the app and its sudoers rule.
set -euo pipefail
pkill -x Brooklyn || true
sudo /usr/bin/pmset -a disablesleep 0
sudo rm -f /etc/sudoers.d/brooklyn /etc/sudoers.d/nosleep
rm -rf /Applications/Brooklyn.app
defaults delete com.robertleib.brooklyn 2>/dev/null || true
echo "Brooklyn removed. Normal sleep restored."
