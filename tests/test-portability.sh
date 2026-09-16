#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="$REPO_DIR/.config"
PACKAGES="$REPO_DIR/manifests/packages-official.txt"

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

if rg -n '/home/rp34|hwmon[0-9]+' "$CONFIG_DIR"; then
    fail 'author-machine paths or unstable hwmon indices remain'
fi

if rg -n 'output[[:space:]]*=[[:space:]]*"eDP-1".*disabled[[:space:]]*=[[:space:]]*true' "$CONFIG_DIR/hypr"; then
    fail 'internal laptop display is disabled'
fi

if rg -n 'w3\.png' "$CONFIG_DIR"; then
    fail 'configuration references the nonexistent w3.png asset'
fi

grep -q 'browser[[:space:]]*=[[:space:]]*"firefox"' "$CONFIG_DIR/hypr/hyprland.lua" \
    || fail 'browser is not aligned with the official package manifest'

for package_name in dunst network-manager-applet polkit-kde-agent playerctl pavucontrol jq imagemagick papirus-icon-theme brightnessctl blueman hypridle rtkit libnotify sudo util-linux; do
    grep -qx "$package_name" "$PACKAGES" || fail "missing official dependency: $package_name"
done

HYPRIDLE_CONFIG="$CONFIG_DIR/hypr/hypridle.conf"
[[ -f "$HYPRIDLE_CONFIG" ]] || fail 'Hypridle configuration is missing'
grep -q '^ *before_sleep_cmd = loginctl lock-session' "$HYPRIDLE_CONFIG" \
    || fail 'session is not locked before suspend'
grep -q '^ *lock_cmd = pidof hyprlock || hyprlock' "$HYPRIDLE_CONFIG" \
    || fail 'Hypridle does not start Hyprlock safely'
grep -q 'hypridle' "$CONFIG_DIR/hypr/hyprland.lua" \
    || fail 'Hypridle is not started with the Hyprland session'
grep -Fq "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'" "$HYPRIDLE_CONFIG" \
    || fail 'Hypridle does not use the Hyprland 0.56 Lua DPMS disable dispatcher'
grep -Fq "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'" "$HYPRIDLE_CONFIG" \
    || fail 'Hypridle does not use the Hyprland 0.56 Lua DPMS enable dispatcher'
if grep -Eq 'hyprctl dispatch dpms (off|on)' "$HYPRIDLE_CONFIG"; then
    fail 'Hypridle still contains the obsolete pre-Lua DPMS dispatcher'
fi

for command_name in waybar dunst nm-applet wl-paste cliphist awww hyprlock wlogout quickshell grim slurp wl-copy wpctl playerctl pavucontrol brightnessctl jq; do
    grep -q "$command_name" "$REPO_DIR/manifests/runtime-commands.tsv" \
        || fail "runtime command is not declared: $command_name"
done

WAYBAR_CONFIG="$CONFIG_DIR/waybar/config.jsonc"
for module_name in hyprland/workspaces network tray; do
    grep -q "\"$module_name\"" "$WAYBAR_CONFIG" \
        || fail "Waybar does not expose required usability module: $module_name"
done
grep -q 'nm-connection-editor' "$WAYBAR_CONFIG" \
    || fail 'Waybar network module does not provide a clickable connection editor'
grep -q '^nm-connection-editor[[:space:]]' "$REPO_DIR/manifests/runtime-commands.tsv" \
    || fail 'NetworkManager connection editor is not declared as a runtime command'
jq -e '
    .["custom/internal-storage"].exec == "$HOME/.config/waybar/scripts/internal_storage_status.sh" and
    .["custom/internal-storage"]["on-click"] == "$HOME/.config/waybar/scripts/internal_storage_toggle.sh" and
    .["custom/internal-storage"]["return-type"] == "json" and
    (."modules-right" | index("custom/internal-storage") != null)
' "$WAYBAR_CONFIG" >/dev/null \
    || fail 'Waybar internal-storage status/toggle module is incomplete'
for storage_script in internal_storage_status.sh internal_storage_toggle.sh; do
    [[ -f "$CONFIG_DIR/waybar/scripts/$storage_script" ]] \
        || fail "Waybar storage script is missing: $storage_script"
done
for storage_command in notify-send findmnt sudo; do
    grep -q "^${storage_command}[[:space:]]" "$REPO_DIR/manifests/runtime-commands.tsv" \
        || fail "Waybar storage runtime command is not declared: $storage_command"
done

KEYBINDS_CONFIG="$CONFIG_DIR/hypr/keybinds.lua"
grep -Fq 'for i = 1, 9 do' "$KEYBINDS_CONFIG" \
    || fail 'nine GNOME-compatible numpad workspaces are not declared'
grep -Fq 'hl.workspace_rule({ workspace = tostring(i), persistent = true })' "$KEYBINDS_CONFIG" \
    || fail 'workspaces 1 through 9 are not persistent'
grep -Fq 'local keypad_key = "KP_" .. i' "$KEYBINDS_CONFIG" \
    || fail 'numpad workspace keysyms are not generated'
grep -Fq 'hl.bind(keypad_key, hl.dsp.focus({ workspace = i }))' "$KEYBINDS_CONFIG" \
    || fail 'bare numpad keys do not switch workspaces'
grep -Fq 'hl.bind("CTRL + " .. keypad_key, hl.dsp.window.move({ workspace = i }))' "$KEYBINDS_CONFIG" \
    || fail 'Ctrl+numpad does not move the active window'

while IFS=$'\t' read -r label asset; do
    [[ "$label" == 'label' || -z "$label" ]] && continue
    [[ -f "$REPO_DIR/$asset" ]] || fail "declared asset is missing: $asset"
done < "$REPO_DIR/manifests/assets.tsv"

if rg -n 'CaskaydiaCove|Iosevka' "$CONFIG_DIR/hypr/hyprlock.conf"; then
    fail 'Hyprlock references fonts outside the selected portable font set'
fi

if [[ -f "$CONFIG_DIR/gtk-3.0/bookmarks" ]]; then
    fail 'personal GTK bookmarks must not be shipped as managed config'
fi

grep -q 'pcall(require, "hardware")' "$CONFIG_DIR/hypr/hyprland.lua" \
    || fail 'portable config does not load an optional hardware profile safely'

HARDWARE_PROFILE="$REPO_DIR/profiles/acer-predator/.config/hypr/hardware.lua"
[[ -f "$HARDWARE_PROFILE" ]] || fail 'Acer Predator hardware profile is missing'
if rg -n 'AQ_DRM_DEVICES|WLR_DRM_DEVICES|__GLX_VENDOR_LIBRARY_NAME[[:space:]]*.*nvidia' "$HARDWARE_PROFILE"; then
    fail 'Acer profile forces the discrete GPU as the compositor renderer'
fi

printf 'All portability checks passed.\n'
