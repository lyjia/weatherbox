#!/bin/bash
# Bootstrap shim for WeatherBox setup.
# Installs Ruby and git if needed, pulls the latest code as the clone's owner
# (so the owner's SSH deploy key is used), then delegates to initial_setup.rb.
#
# Usage: sudo script/initial_setup.sh [--pull=yes|no] [initial_setup.rb options]
set -euo pipefail

DEFAULT_PULL="yes"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PULL="$DEFAULT_PULL"
PASSTHROUGH_ARGS=()

# Consume --pull=yes|no; pass every other argument through to the Ruby script.
parse_args() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            --pull=yes | --pull=no)
                PULL="${arg#--pull=}"
                ;;
            --pull | --pull=*)
                echo "Error: --pull requires a value of yes or no." >&2
                exit 1
                ;;
            *)
                PASSTHROUGH_ARGS+=("$arg")
                ;;
        esac
    done
}

# Install the packages for any of the given commands that are missing.
# Each command name matches its Debian package name.
install_missing_commands() {
    local missing=()
    local cmd
    for cmd in "$@"; do
        command -v "$cmd" > /dev/null 2>&1 || missing+=("$cmd")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "Installing missing packages: ${missing[*]}"
        apt-get update
        apt-get install -y "${missing[@]}"
    fi
}

# Fast-forward the clone as its owner. A login shell (runuser -l) resets HOME
# so that git and ssh find the owner's ~/.ssh and deploy key. A failed pull is
# not fatal: setup continues with the code already present.
pull_latest() {
    local owner
    if [ "$PULL" = "no" ]; then
        echo "Skipping git pull (--pull=no)."
        return
    fi
    if [ ! -e "$REPO_DIR/.git" ]; then
        echo "Skipping git pull: $REPO_DIR is not a git repository."
        return
    fi
    owner="$(stat -c %U "$REPO_DIR")"
    echo "Pulling latest code as $owner..."
    if ! runuser -l "$owner" -c "git -C $(printf '%q' "$REPO_DIR") pull --ff-only"; then
        echo "WARNING: git pull failed; continuing with the code already present." >&2
    fi
}

parse_args "$@"

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: this script must be run as root (use sudo)." >&2
    exit 1
fi

install_missing_commands ruby git
pull_latest

# Run the Ruby installer as updated by the pull.
exec ruby "$REPO_DIR/script/initial_setup.rb" "${PASSTHROUGH_ARGS[@]}"
