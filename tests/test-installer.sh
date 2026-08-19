#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALLER="$REPO_DIR/install.sh"
PASS_COUNT=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

new_fixture() {
    FIXTURE_ROOT="$(mktemp -d /tmp/43pr-installer-test.XXXXXX)"
    TEST_HOME="$FIXTURE_ROOT/home"
    TEST_BIN="$FIXTURE_ROOT/bin"
    TEST_OS_RELEASE="$FIXTURE_ROOT/os-release"
    mkdir -p "$TEST_HOME" "$TEST_BIN"
    printf 'ID=arch\nPRETTY_NAME="Arch Linux Test"\n' > "$TEST_OS_RELEASE"
}

cleanup_fixture() {
    if [[ -n "${FIXTURE_ROOT:-}" && -d "$FIXTURE_ROOT" ]]; then
        rm -rf -- "$FIXTURE_ROOT"
    fi
}

run_installer() {
    HOME="$TEST_HOME" \
        PATH="$TEST_BIN:/usr/bin:/bin" \
        DOTFILES_OS_RELEASE_FILE="$TEST_OS_RELEASE" \
        bash "$INSTALLER" "$@"
}

trap cleanup_fixture EXIT

new_fixture
mkdir -p "$TEST_HOME/.config/hypr"
printf 'existing\n' > "$TEST_HOME/.config/hypr/local.conf"
before="$(find "$TEST_HOME" -mindepth 1 -printf '%P\n' | sort)"
run_installer --dry-run --config-only --profile acer-predator > "$FIXTURE_ROOT/dry-run.log"
after="$(find "$TEST_HOME" -mindepth 1 -printf '%P\n' | sort)"
[[ "$before" == "$after" ]] || fail 'dry-run modified HOME'
grep -q 'Mode:.*dry-run' "$FIXTURE_ROOT/dry-run.log" || fail 'dry-run preflight did not identify dry-run mode'
grep -q 'would back up .config/hypr' "$FIXTURE_ROOT/dry-run.log" || fail 'dry-run did not report a managed conflict'
pass 'dry-run is non-mutating and reports its mode'
cleanup_fixture

new_fixture
if run_installer --definitely-unknown >"$FIXTURE_ROOT/unknown.log" 2>&1; then
    fail 'unknown option unexpectedly succeeded'
fi
grep -qi 'unknown option' "$FIXTURE_ROOT/unknown.log" || fail 'unknown option did not explain failure'
pass 'unknown options fail closed'
cleanup_fixture

new_fixture
mkdir -p "$TEST_HOME/.config/hypr"
printf 'user-owned-before\n' > "$TEST_HOME/.config/hypr/hyprland.lua"
printf 'must-survive\n' > "$TEST_HOME/.config/unmanaged.txt"
run_installer --config-only --profile acer-predator --non-interactive > "$FIXTURE_ROOT/install.log"
[[ -f "$TEST_HOME/.config/hypr/hyprland.lua" ]] || fail 'managed Hyprland config was not installed'
[[ "$(cat "$TEST_HOME/.config/unmanaged.txt")" == 'must-survive' ]] || fail 'unmanaged file was modified'
manifest="$(find "$TEST_HOME/.config-backups" -name transaction.tsv -type f -print -quit)"
[[ -n "$manifest" && -f "$manifest" ]] || fail 'transaction manifest was not created'
backup_dir="$(dirname "$manifest")"
[[ "$(cat "$backup_dir/.config/hypr/hyprland.lua")" == 'user-owned-before' ]] || fail 'managed conflict was not backed up'
pass 'configuration install backs up conflicts and preserves unmanaged files'

first_hash="$(sha256sum "$TEST_HOME/.config/hypr/hyprland.lua" | awk '{print $1}')"
run_installer --config-only --profile acer-predator --non-interactive > "$FIXTURE_ROOT/rerun.log"
second_hash="$(sha256sum "$TEST_HOME/.config/hypr/hyprland.lua" | awk '{print $1}')"
[[ "$first_hash" == "$second_hash" ]] || fail 'rerun changed installed content unexpectedly'
[[ "$(cat "$TEST_HOME/.config/unmanaged.txt")" == 'must-survive' ]] || fail 'rerun modified unmanaged file'
pass 'configuration install is idempotent for managed content'

run_installer --restore "$manifest" --non-interactive > "$FIXTURE_ROOT/restore.log"
[[ "$(cat "$TEST_HOME/.config/hypr/hyprland.lua")" == 'user-owned-before' ]] || fail 'restore did not recover prior config'
[[ "$(cat "$TEST_HOME/.config/unmanaged.txt")" == 'must-survive' ]] || fail 'restore modified unmanaged file'
pass 'transaction restore recovers prior managed content only'

printf 'All %d installer behavior tests passed.\n' "$PASS_COUNT"
