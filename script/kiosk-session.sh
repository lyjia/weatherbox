#!/bin/bash
# xinit client script for WeatherBox kiosk mode.
# Configures display rotation, disables screen blanking, and runs Firefox
# in kiosk mode with automatic restart on crash.

set -euo pipefail

SETTINGS_FILE="/opt/weatherbox/settings.json"

OUTPUT=$(jq -r '.kiosk.display_output // "auto"' "$SETTINGS_FILE")
ROTATION=$(jq -r '.kiosk.rotation // "normal"' "$SETTINGS_FILE")
URL=$(jq -r '.kiosk.url // "http://localhost:3000"' "$SETTINGS_FILE")

# Apply display rotation
if [ "$OUTPUT" != "auto" ]; then
    xrandr --output "$OUTPUT" --rotate "$ROTATION"
fi

# Disable screen blanking and DPMS
xset s off
xset -dpms
xset s noblank

# Hide cursor after 3 seconds of inactivity
unclutter -idle 3 -root &

# Wait for WeatherBox to become available (up to 60 seconds)
for i in $(seq 1 60); do
    curl -sf http://localhost:3000/up > /dev/null && break
    sleep 1
done

# Run Firefox in kiosk mode; restart on exit
while true; do
    firefox-esr --kiosk "$URL"
    sleep 2
done
