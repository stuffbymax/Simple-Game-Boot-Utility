#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -n "${DISPLAY:-}" ]; then
    exec bash "$SCRIPT_DIR/xmb-desktop.sh" "$@"
fi

exec bash "$SCRIPT_DIR/xmb-ui.sh" --preview
