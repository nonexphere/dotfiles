#!/usr/bin/env bash

set -euo pipefail

readonly HELPER='/usr/local/libexec/arch-internal-storage-control'

if output="$(sudo -n "$HELPER" toggle 2>&1)"; then
    if command -v notify-send >/dev/null 2>&1; then
        notify-send 'Shared ZFS storage' "$output"
    fi
else
    rc=$?
    if command -v notify-send >/dev/null 2>&1; then
        notify-send --urgency=critical 'Shared ZFS storage' "$output"
    fi
    printf '%s\n' "$output" >&2
    exit "$rc"
fi
