#!/usr/bin/env bash

set -euo pipefail

readonly MOUNT_ROOT='/mnt/internal-arch'
readonly -a DATASETS=(
    'internal/personal|personal'
    'internal/personal/mozilla|personal/mozilla'
    'internal/personal/videos|personal/videos'
    'internal/data|data'
    'internal/media|media'
    'internal/media/books|media/books'
    'internal/backup|backup'
    'internal/backup/codex-sessions|backup/codex-sessions'
    'internal/backup/gemini|backup/gemini'
    'internal/images|images'
    'internal/iso|iso'
    'internal/llms|llms'
    'internal/llms/gguf|llms/gguf'
    'internal/llms/rembg|llms/rembg'
    'internal/archive|archive'
    'internal/archive/projects|archive/projects'
)

mounted=0
mismatched=0

for mapping in "${DATASETS[@]}"; do
    IFS='|' read -r dataset relative_target <<< "$mapping"
    target="$MOUNT_ROOT/$relative_target"
    source="$(findmnt -rn --mountpoint "$target" -o SOURCE 2>/dev/null || true)"
    if [[ "$source" == "$dataset" ]]; then
        mounted=$((mounted + 1))
    elif [[ -n "$source" ]]; then
        mismatched=$((mismatched + 1))
    fi
done

total="${#DATASETS[@]}"
if ((mounted == total && mismatched == 0)); then
    text='󰋊 RO'
    class='mounted'
    tooltip="Shared data mounted read-only ($mounted/$total). Click to unmount."
elif ((mounted == 0 && mismatched == 0)); then
    text='󰋊 Off'
    class='unmounted'
    tooltip='Shared data is unmounted. Click to mount the read-only allowlist.'
else
    text='󰋊 Partial'
    class='partial'
    tooltip="Shared data is partially or unexpectedly mounted ($mounted/$total exact, $mismatched mismatched). Use the terminal to inspect it."
fi

jq -cn --arg text "$text" --arg class "$class" --arg tooltip "$tooltip" \
    '{text: $text, class: $class, tooltip: $tooltip}'
