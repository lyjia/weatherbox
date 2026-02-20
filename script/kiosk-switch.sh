#!/bin/bash
# Switch between WeatherBox kiosk and MATE desktop sessions.
# Usage: kiosk-switch.sh [kiosk|mate|status]
# Requires sudo when switching sessions.

set -euo pipefail

usage() {
    echo "Usage: $0 [kiosk|mate|status]"
    echo ""
    echo "  kiosk   Stop MATE session and start kiosk (Firefox fullscreen)"
    echo "  mate    Stop kiosk session and start MATE desktop"
    echo "  status  Show which session is currently active"
    exit 1
}

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "Error: switching sessions requires root. Use sudo." >&2
        exit 1
    fi
}

status() {
    local kiosk_active mate_active
    kiosk_active=$(systemctl is-active weatherbox-kiosk.service 2>/dev/null || true)
    mate_active=$(systemctl is-active weatherbox-mate.service 2>/dev/null || true)

    if [ "$kiosk_active" = "active" ]; then
        echo "Active session: kiosk"
    elif [ "$mate_active" = "active" ]; then
        echo "Active session: mate"
    else
        echo "No session is currently active"
    fi
}

case "${1:-}" in
    kiosk)
        check_root
        systemctl stop weatherbox-mate.service 2>/dev/null || true
        systemctl start weatherbox-kiosk.service
        echo "Switched to kiosk session"
        ;;
    mate)
        check_root
        systemctl stop weatherbox-kiosk.service 2>/dev/null || true
        systemctl start weatherbox-mate.service
        echo "Switched to MATE session"
        ;;
    status)
        status
        ;;
    *)
        usage
        ;;
esac
