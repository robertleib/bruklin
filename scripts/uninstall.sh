#!/bin/bash
# Quits brüklin, restores normal sleep, and removes the app and its sudoers rule.
# Also cleans up earlier builds named Brooklyn or NoSleep.
set -euo pipefail
pkill -x bruklin || true
pkill -x Brooklyn || true
sudo /usr/bin/pmset -a disablesleep 0
sudo rm -f /etc/sudoers.d/bruklin /etc/sudoers.d/brooklyn /etc/sudoers.d/nosleep
rm -rf "/Applications/brüklin.app" /Applications/Brooklyn.app /Applications/NoSleep.app
defaults delete com.robertleib.bruklin 2>/dev/null || true
defaults delete com.robertleib.brooklyn 2>/dev/null || true
echo "brüklin removed. Normal sleep restored."
