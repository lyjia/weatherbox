#!/bin/bash
# xinit client script for WeatherBox MATE desktop session.
# Configures display rotation, disables screen blanking, and launches MATE.

set -euo pipefail

SETTINGS_FILE="/opt/weatherbox/settings.json"

OUTPUT=$(jq -r '.kiosk.display_output // "auto"' "$SETTINGS_FILE")
ROTATION=$(jq -r '.kiosk.rotation // "normal"' "$SETTINGS_FILE")

# Apply display rotation
if [ "$OUTPUT" != "auto" ]; then
    xrandr --output "$OUTPUT" --rotate "$ROTATION"
fi

# Disable screen blanking and DPMS
xset s off
xset -dpms
xset s noblank

exec mate-session
