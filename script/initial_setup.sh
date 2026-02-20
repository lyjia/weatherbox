#!/bin/bash
# Bootstrap shim for WeatherBox kiosk setup.
# Installs Ruby if needed, then delegates to initial_setup.rb.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: this script must be run as root (use sudo)." >&2
    exit 1
fi

if ! command -v ruby > /dev/null 2>&1; then
    echo "Ruby not found. Installing from system packages..."
    apt-get update
    apt-get install -y ruby
fi

exec ruby "$(dirname "$0")/initial_setup.rb" "$@"
