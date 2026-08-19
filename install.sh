#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.config"
BACKUP_ROOT="$HOME/.config-backups"
MANAGED_PATHS_FILE="$REPO_DIR/manifests/managed-paths.txt"
OFFICIAL_PACKAGES_FILE="$REPO_DIR/manifests/packages-official.txt"
AUR_PACKAGES_FILE="$REPO_DIR/manifests/packages-aur.txt"
RUNTIME_COMMANDS_FILE="$REPO_DIR/manifests/runtime-commands.tsv"
ASSETS_FILE="$REPO_DIR/manifests/assets.tsv"

DRY_RUN=false
INSTALL_PACKAGES=true
INSTALL_CONFIG=true
NON_INTERACTIVE=false
WITH_AUR=false
CHECK_ONLY=false
PROFILE="portable"
RESTORE_MANIFEST=""

info() { printf '\n[INFO] %s\n' "$1"; }
success() { printf '\n[DONE] %s\n' "$1"; }
warning() { printf '\n[WARN] %s\n' "$1"; }
error() { printf '\n[ERROR] %s\n' "$1" >&2; }

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --dry-run              Print the plan without modifying packages or HOME.
  --check                Validate files, assets and runtime dependencies only.
  --packages-only        Install declared packages without copying config.
  --config-only          Install managed config without installing packages.
  --profile NAME         Apply a profile from profiles/NAME (default: portable).
  --with-aur             Install reviewed AUR manifest via paru/yay.
  --non-interactive      Pass noninteractive flags to package managers.
  --restore MANIFEST     Restore one transaction manifest.
  --help                 Show this help.
EOF
}

while (($# > 0)); do
    case "$1" in
        --dry-run) DRY_RUN=true ;;
        --check) CHECK_ONLY=true; INSTALL_PACKAGES=false; INSTALL_CONFIG=false ;;
        --packages-only) INSTALL_PACKAGES=true; INSTALL_CONFIG=false ;;
        --config-only) INSTALL_PACKAGES=false; INSTALL_CONFIG=true ;;
        --profile)
            (($# >= 2)) || { error '--profile requires a value'; exit 2; }
            PROFILE="$2"
            shift
            ;;
        --with-aur) WITH_AUR=true ;;
        --non-interactive) NON_INTERACTIVE=true ;;
        --restore)
            (($# >= 2)) || { error '--restore requires a transaction manifest'; exit 2; }
            RESTORE_MANIFEST="$2"
            INSTALL_PACKAGES=false
            INSTALL_CONFIG=false
            shift
            ;;
        --help) usage; exit 0 ;;
        *) error "Unknown option: $1"; usage >&2; exit 2 ;;
    esac
    shift
done

if [[ "${EUID}" -eq 0 ]]; then
    error 'Do not run this installer as root.'
    exit 1
fi

validate_relative_path() {
    local relative_path="$1"
    [[ -n "$relative_path" ]] || return 1
    [[ "$relative_path" != /* ]] || return 1
    [[ "$relative_path" != *'..'* ]] || return 1
    case "$relative_path" in
        .config/*|Pictures/Wallpapers) return 0 ;;
        *) return 1 ;;
    esac
}

source_for_path() {
    local relative_path="$1"
    case "$relative_path" in
        .config/*) printf '%s/%s\n' "$REPO_DIR" "$relative_path" ;;
        Pictures/Wallpapers) printf '%s/Wallpapers\n' "$REPO_DIR" ;;
        *) return 1 ;;
    esac
}

restore_transaction() {
    local manifest="$1"
    local expected_root manifest_real manifest_row
    local -a manifest_rows
    [[ -f "$manifest" ]] || { error "Restore manifest does not exist: $manifest"; exit 1; }
    expected_root="$(realpath -m "$BACKUP_ROOT")/"
    manifest_real="$(realpath -m "$manifest")"
    [[ "$manifest_real" == "$expected_root"* ]] || {
        error 'Restore manifest must be below ~/.config-backups.'
        exit 1
    }

    info "Restoring transaction: $manifest_real"
    mapfile -t manifest_rows < "$manifest_real"
    for manifest_row in "${manifest_rows[@]}"; do
        IFS=$'\t' read -r action relative_path <<< "$manifest_row"
        [[ "$action" == 'action' ]] && continue
        validate_relative_path "$relative_path" || {
            error "Unsafe path in transaction manifest: $relative_path"
            exit 1
        }
        destination="$HOME/$relative_path"
        backup_path="$(dirname "$manifest_real")/$relative_path"
        if [[ "$DRY_RUN" == true ]]; then
            printf '  would restore %s (%s)\n' "$relative_path" "$action"
            continue
        fi
        rm -rf -- "$destination"
        if [[ "$action" == 'backup' ]]; then
            mkdir -p "$(dirname "$destination")"
            cp -a -- "$backup_path" "$destination"
        elif [[ "$action" != 'created' ]]; then
            error "Unknown transaction action: $action"
            exit 1
        fi
    done
    success 'Transaction restored.'
}

if [[ -n "$RESTORE_MANIFEST" ]]; then
    restore_transaction "$RESTORE_MANIFEST"
    exit 0
fi

OS_RELEASE_FILE="${DOTFILES_OS_RELEASE_FILE:-/etc/os-release}"
[[ -f "$OS_RELEASE_FILE" ]] || { error "Cannot read OS release file: $OS_RELEASE_FILE"; exit 1; }
# shellcheck disable=SC1090
source "$OS_RELEASE_FILE"
if [[ "${ID:-}" != 'arch' && "${ID_LIKE:-}" != *arch* ]]; then
    error 'This installer is intended for Arch-compatible Linux distributions.'
    error "Detected: ${PRETTY_NAME:-unknown}"
    exit 1
fi

[[ -f "$MANAGED_PATHS_FILE" ]] || { error "Missing manifest: $MANAGED_PATHS_FILE"; exit 1; }
[[ -f "$OFFICIAL_PACKAGES_FILE" ]] || { error "Missing manifest: $OFFICIAL_PACKAGES_FILE"; exit 1; }
[[ -f "$AUR_PACKAGES_FILE" ]] || { error "Missing manifest: $AUR_PACKAGES_FILE"; exit 1; }
[[ -f "$RUNTIME_COMMANDS_FILE" ]] || { error "Missing manifest: $RUNTIME_COMMANDS_FILE"; exit 1; }
[[ -f "$ASSETS_FILE" ]] || { error "Missing manifest: $ASSETS_FILE"; exit 1; }
if [[ "$PROFILE" != 'portable' && ! -d "$REPO_DIR/profiles/$PROFILE" ]]; then
    error "Unknown profile: $PROFILE"
    exit 1
fi

mapfile -t MANAGED_PATHS < <(grep -vE '^[[:space:]]*(#|$)' "$MANAGED_PATHS_FILE")
mapfile -t OFFICIAL_PACKAGES < <(grep -vE '^[[:space:]]*(#|$)' "$OFFICIAL_PACKAGES_FILE")
mapfile -t AUR_PACKAGES < <(grep -vE '^[[:space:]]*(#|$)' "$AUR_PACKAGES_FILE")

mode='install'
[[ "$DRY_RUN" == true ]] && mode='dry-run'
[[ "$CHECK_ONLY" == true ]] && mode='check'
info 'Preflight'
printf '  Distribution: %s\n' "${PRETTY_NAME:-unknown}"
printf '  User: %s\n' "$(id -un)"
printf '  HOME: %s\n' "$HOME"
printf '  Mode: %s\n' "$mode"
printf '  Profile: %s\n' "$PROFILE"
printf '  Install packages: %s\n' "$INSTALL_PACKAGES"
printf '  Install config: %s\n' "$INSTALL_CONFIG"
printf '  Official packages: %d\n' "${#OFFICIAL_PACKAGES[@]}"
printf '  AUR packages: %d (enabled: %s)\n' "${#AUR_PACKAGES[@]}" "$WITH_AUR"
printf '  Managed paths: %d\n' "${#MANAGED_PATHS[@]}"
if [[ -n "${XDG_RUNTIME_DIR:-}" && -S "${XDG_RUNTIME_DIR}/bus" ]]; then
    printf '  User session bus: available\n'
else
    printf '  User session bus: unavailable (service starts deferred)\n'
fi

check_repository() {
    local failed=false relative_path source_path command_name package_name requirement label asset command_path
    for relative_path in "${MANAGED_PATHS[@]}"; do
        if ! validate_relative_path "$relative_path"; then
            error "Unsafe managed path: $relative_path"
            failed=true
            continue
        fi
        source_path="$(source_for_path "$relative_path")"
        if [[ ! -e "$source_path" ]]; then
            error "Managed source is missing: $source_path"
            failed=true
        fi
    done
    if grep -R -nE '/home/rp34|hwmon[0-9]+' "$REPO_DIR/.config" >/dev/null 2>&1; then
        error 'Machine-specific paths remain in active configuration.'
        failed=true
    fi
    while IFS=$'\t' read -r command_name package_name requirement; do
        [[ "$command_name" == 'command' || -z "$command_name" || "$requirement" != 'required' ]] && continue
        if [[ "$command_name" == /* ]]; then
            command_path="${DOTFILES_ROOT_PREFIX:-}$command_name"
            [[ -x "$command_path" ]] && continue
        elif command -v "$command_name" >/dev/null 2>&1; then
            continue
        fi
        error "Missing required command: $command_name (package: $package_name)"
        failed=true
    done < "$RUNTIME_COMMANDS_FILE"
    while IFS=$'\t' read -r label asset; do
        [[ "$label" == 'label' || -z "$label" ]] && continue
        if [[ "$asset" == /* || "$asset" == *'..'* || ! -f "$REPO_DIR/$asset" ]]; then
            error "Missing or unsafe declared asset: $asset"
            failed=true
        fi
    done < "$ASSETS_FILE"
    [[ "$failed" == false ]]
}

if [[ "$CHECK_ONLY" == true ]]; then
    check_repository
    success 'Repository checks passed.'
    exit 0
fi

install_packages() {
    if [[ "$DRY_RUN" == true ]]; then
        printf '  would install official packages: %s\n' "${OFFICIAL_PACKAGES[*]}"
        if [[ "$WITH_AUR" == true ]]; then
            printf '  would install reviewed AUR packages: %s\n' "${AUR_PACKAGES[*]}"
        fi
        return
    fi
    command -v sudo >/dev/null 2>&1 || { error 'sudo is required for official packages.'; exit 1; }
    command -v pacman >/dev/null 2>&1 || { error 'pacman is required for official packages.'; exit 1; }
    pacman_args=(-S --needed)
    [[ "$NON_INTERACTIVE" == true ]] && pacman_args+=(--noconfirm)
    sudo pacman "${pacman_args[@]}" "${OFFICIAL_PACKAGES[@]}"

    if [[ "$WITH_AUR" == true && "${#AUR_PACKAGES[@]}" -gt 0 ]]; then
        if command -v paru >/dev/null 2>&1; then
            aur_helper=paru
        elif command -v yay >/dev/null 2>&1; then
            aur_helper=yay
        else
            error 'Reviewed AUR packages requested, but neither paru nor yay is installed.'
            exit 1
        fi
        aur_args=(-S --needed)
        [[ "$NON_INTERACTIVE" == true ]] && aur_args+=(--noconfirm)
        "$aur_helper" "${aur_args[@]}" "${AUR_PACKAGES[@]}"
    fi
}

install_config() {
    local timestamp backup_dir transaction relative_path source_path destination profile_source action
    timestamp="$(date '+%Y-%m-%d_%H-%M-%S')"
    backup_dir="$BACKUP_ROOT/$timestamp"
    while [[ -e "$backup_dir" ]]; do
        backup_dir="${backup_dir}-$$"
    done
    transaction="$backup_dir/transaction.tsv"

    if [[ "$DRY_RUN" == true ]]; then
        for relative_path in "${MANAGED_PATHS[@]}"; do
            if [[ -e "$HOME/$relative_path" || -L "$HOME/$relative_path" ]]; then
                printf '  would back up %s\n' "$relative_path"
            fi
            printf '  would install %s\n' "$relative_path"
        done
        return
    fi

    mkdir -p "$backup_dir"
    printf 'action\tpath\n' > "$transaction"
    for relative_path in "${MANAGED_PATHS[@]}"; do
        validate_relative_path "$relative_path" || { error "Unsafe managed path: $relative_path"; exit 1; }
        source_path="$(source_for_path "$relative_path")"
        destination="$HOME/$relative_path"
        action='created'
        if [[ -e "$destination" || -L "$destination" ]]; then
            action='backup'
            mkdir -p "$backup_dir/$(dirname "$relative_path")"
            cp -a -- "$destination" "$backup_dir/$relative_path"
            rm -rf -- "$destination"
        fi
        mkdir -p "$(dirname "$destination")"
        cp -a -- "$source_path" "$destination"

        profile_source="$REPO_DIR/profiles/$PROFILE/$relative_path"
        if [[ "$PROFILE" != 'portable' && -e "$profile_source" ]]; then
            if [[ -d "$profile_source" ]]; then
                cp -a -- "$profile_source/." "$destination/"
            else
                cp -a -- "$profile_source" "$destination"
            fi
        fi
        printf '%s\t%s\n' "$action" "$relative_path" >> "$transaction"
    done

    if [[ -d "$CONFIG_DIR/hypr/scripts" ]]; then
        find "$CONFIG_DIR/hypr/scripts" -type f -exec chmod +x {} \;
    fi
    if [[ -d "$CONFIG_DIR/waybar/scripts" ]]; then
        find "$CONFIG_DIR/waybar/scripts" -type f -exec chmod +x {} \;
    fi
    printf 'Transaction manifest: %s\n' "$transaction"
}

[[ "$INSTALL_PACKAGES" == true ]] && install_packages
[[ "$INSTALL_CONFIG" == true ]] && install_config

if [[ "$DRY_RUN" == false && -n "${XDG_RUNTIME_DIR:-}" && -S "${XDG_RUNTIME_DIR}/bus" ]]; then
    info 'A live user bus is available; PipeWire services are managed by Arch user presets/socket activation.'
else
    warning 'No live user bus; user service activation is deferred until login.'
fi

success 'Requested operations completed.'
