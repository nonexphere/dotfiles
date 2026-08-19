#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIXTURE_ROOT="$(mktemp -d /tmp/43pr-check-test.XXXXXX)"
TEST_HOME="$FIXTURE_ROOT/home"
TEST_BIN="$FIXTURE_ROOT/bin"
TEST_OS_RELEASE="$FIXTURE_ROOT/os-release"

cleanup() { rm -rf -- "$FIXTURE_ROOT"; }
trap cleanup EXIT

mkdir -p "$TEST_HOME" "$TEST_BIN"
printf 'ID=arch\nPRETTY_NAME="Arch Linux Test"\n' > "$TEST_OS_RELEASE"

while IFS=$'\t' read -r command_name _package requirement; do
    [[ "$command_name" == 'command' || -z "$command_name" || "$requirement" != 'required' ]] && continue
    printf '#!/usr/bin/env bash\nexit 0\n' > "$TEST_BIN/$command_name"
    chmod +x "$TEST_BIN/$command_name"
done < "$REPO_DIR/manifests/runtime-commands.tsv"

HOME="$TEST_HOME" \
PATH="$TEST_BIN:/usr/bin:/bin" \
DOTFILES_OS_RELEASE_FILE="$TEST_OS_RELEASE" \
    bash "$REPO_DIR/install.sh" --check --profile acer-predator > "$FIXTURE_ROOT/pass.log"

rm -- "$TEST_BIN/hyprlock"
if HOME="$TEST_HOME" \
    PATH="$TEST_BIN:/usr/bin:/bin" \
    DOTFILES_OS_RELEASE_FILE="$TEST_OS_RELEASE" \
        bash "$REPO_DIR/install.sh" --check --profile acer-predator > "$FIXTURE_ROOT/fail.log" 2>&1; then
    printf 'FAIL: --check succeeded with required command hyprlock absent\n' >&2
    exit 1
fi

grep -q 'hyprlock' "$FIXTURE_ROOT/fail.log" || {
    printf 'FAIL: missing command was not identified\n' >&2
    exit 1
}

printf 'Check-mode dependency validation passed.\n'
