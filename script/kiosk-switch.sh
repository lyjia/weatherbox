#!/bin/bash
# Switch between the WeatherBox kiosk and desktop labwc sessions on tty7.
# Usage: kiosk-switch.sh [kiosk|desktop|status]
# Requires sudo when switching sessions.

set -euo pipefail

MODES=(kiosk desktop)

usage() {
    echo "Usage: $0 [kiosk|desktop|status]"
    echo ""
    echo "  kiosk    Stop the desktop session and start the kiosk (Firefox fullscreen)"
    echo "  desktop  Stop the kiosk session and start the labwc desktop"
    echo "  status   Show which session is currently active"
    exit 1
}

unit() {
    echo "weatherbox-$1.service"
}

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "Error: switching sessions requires root. Use sudo." >&2
        exit 1
    fi
}

status() {
    local mode
    for mode in "${MODES[@]}"; do
        if [ "$(systemctl is-active "$(unit "$mode")" 2>/dev/null || true)" = "active" ]; then
            echo "Active session: $mode"
            return
        fi
    done
    echo "No session is currently active"
}

# Stop every other session, then start the requested one. The units also
# conflict with each other, so starting one stops the other regardless.
switch_to() {
    local target="$1" mode
    check_root
    for mode in "${MODES[@]}"; do
        if [ "$mode" != "$target" ]; then
            systemctl stop "$(unit "$mode")" 2>/dev/null || true
        fi
    done
    systemctl start "$(unit "$target")"
    echo "Switched to $target session"
}

case "${1:-}" in
    kiosk | desktop)
        switch_to "$1"
        ;;
    status)
        status
        ;;
    *)
        usage
        ;;
esac
