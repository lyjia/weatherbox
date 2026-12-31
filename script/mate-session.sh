#!/bin/bash
# xinit client script for WeatherBox MATE desktop session.
# Configures display rotation, disables screen blanking, and launches MATE.

set -euo pipefail

# setup.json lives in the project root, one level above this script.
SETTINGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/setup.json"

OUTPUT=$(jq -r '.display_output // "auto"' "$SETTINGS_FILE")
ROTATION=$(jq -r '.rotation // "normal"' "$SETTINGS_FILE")

# Apply display rotation
if [ "$OUTPUT" != "auto" ]; then
    xrandr --output "$OUTPUT" --rotate "$ROTATION"
fi

# Disable screen blanking and DPMS
xset s off
xset -dpms
xset s noblank

exec mate-session
