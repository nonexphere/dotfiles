# 43PR Hyprland dotfiles — portable Arch fork

This fork preserves the visual setup from [43PR/dotfiles](https://github.com/43PR/dotfiles) while making installation explicit, recoverable, and portable. It targets current Arch Linux and Hyprland 0.56.x.

The `acer-predator` profile is maintained for an Acer Predator Helios 300 PH315-52 with Intel UHD 630 and NVIDIA RTX 2060 Mobile. The portable base does not disable the laptop panel or force a discrete rendering GPU.

## Features

- Hyprland Lua configuration
- Waybar, Rofi, Hyprlock and Wlogout
- Quickshell wallpaper selector
- Clipboard history and screenshots
- PipeWire media controls
- Transactional configuration backups and restore
- Non-mutating dry-run and dependency checks
- Separate official Arch and reviewed AUR manifests

## Scope boundary

This repository installs desktop packages and user configuration only. It does **not** configure:

- filesystems or ZFS datasets;
- kernels, initramfs or ZFS modules;
- NVIDIA kernel drivers or PRIME;
- bootloaders, ZFSBootMenu, EFI files or EFI variables;
- system users, sudo, display managers or system services.

Those belong to the operating-system provisioning process. Never run this installer as root.

The shared-storage Waybar frontend expects the machine provisioning layer to
install the root-owned `/usr/local/libexec/arch-internal-storage-control` helper
and its exact-command sudoers policy. The desktop installer never creates or
modifies that privileged helper itself.

## First login quick start

`SUPER` means the Windows/logo key. The session starts Waybar, Dunst,
NetworkManager's tray applet, Hypridle, clipboard history, the Polkit agent and
the wallpaper daemon automatically.

- `SUPER+D`: open the Rofi application menu.
- `SUPER+T`: open Kitty.
- `SUPER+E`: open Thunar.
- `SUPER+B`: open Firefox.
- `SUPER+1` through `SUPER+0`: switch to workspaces 1 through 10.
- `SUPER+SHIFT+1` through `SUPER+SHIFT+0`: move the active window to a workspace.
- Numpad `1` through `9` with Num Lock enabled: switch to persistent workspaces 1 through 9, matching the GNOME bindings on this machine.
- `CTRL` + numpad `1` through `9`: move the active window to the selected workspace.
- `SUPER+Q`: close the active window.
- `SUPER+Tab`: lock the session.
- `SUPER+grave` (the key below Escape): open the logout/power menu.

Waybar displays clickable workspaces on the left and network, audio, tray and
power controls on the right. Click the network indicator to open
`nm-connection-editor`; the tray also exposes the `nm-applet` Wi-Fi menu.

On the Acer Predator installation, the disk icon reports the separately
provisioned shared-ZFS state. Clicking it toggles only the reviewed read-only
dataset allowlist. Actual mounts live below root-owned `/mnt/internal-arch`;
`~/storage` is only a convenience link. A partial or busy state fails closed and
must be inspected in a terminal.

## Package sources

- Official packages: [`manifests/packages-official.txt`](manifests/packages-official.txt)
- Reviewed AUR packages: [`manifests/packages-aur.txt`](manifests/packages-aur.txt)
- Runtime command ownership: [`manifests/runtime-commands.tsv`](manifests/runtime-commands.tsv)
- Managed user paths: [`manifests/managed-paths.txt`](manifests/managed-paths.txt)
- Required repository assets: [`manifests/assets.tsv`](manifests/assets.tsv)

`wlogout` is currently the only AUR dependency. AUR installation is disabled unless `--with-aur` is explicit, and requires an already-reviewed `paru` or `yay` installation. Official packages always go through `pacman`.

## Safe installation order

Clone this fork and pin the reviewed commit before installation:

```bash
git clone https://github.com/nonexphere/dotfiles.git
cd dotfiles
git switch acer-predator-arch-zfs
```

Preview all operations without writing to the package database or home:

```bash
./install.sh --dry-run --profile acer-predator --with-aur
```

Install declared packages. This command deliberately uses `pacman -S --needed`; it never runs an implicit full-system `pacman -Syu`:

```bash
./install.sh --packages-only --profile acer-predator --with-aur
```

Check that every required command and asset is available:

```bash
./install.sh --check --profile acer-predator
```

Install only managed configuration paths:

```bash
./install.sh --config-only --profile acer-predator
```

Use `--non-interactive` only in a controlled provisioning environment after reviewing the dry-run.

## Backups and rollback

Every configuration installation creates a transaction under:

```text
~/.config-backups/YYYY-MM-DD_HH-MM-SS/transaction.tsv
```

Only paths listed in `manifests/managed-paths.txt` are replaced. Existing managed paths are copied into that transaction first; unrelated files remain untouched.

Restore a transaction with:

```bash
./install.sh --restore ~/.config-backups/YYYY-MM-DD_HH-MM-SS/transaction.tsv
```

The restore command accepts manifests only from the current user's `~/.config-backups` tree and rejects absolute or parent-traversal managed paths.

## Acer Predator profile

The profile overlay lives in [`profiles/acer-predator`](profiles/acer-predator). It:

- keeps monitor discovery automatic so `eDP-1` remains available;
- uses Brazilian and US keyboard layouts;
- keeps Intel as the natural low-power compositor path;
- selects Intel's `iHD` VA-API driver;
- leaves NVIDIA application offload to the OS-provided `prime-run` command;
- does not set `AQ_DRM_DEVICES`, global NVIDIA GL vendor overrides, or hard-coded DRM card numbers.

The operating system must install and validate Intel media/Mesa, NVIDIA, PRIME and DRM KMS separately.

## Machine-portability changes

This fork removes the upstream author's `/home/rp34` paths, personal GTK bookmarks, fixed `hwmon5`, disabled internal display and missing `w3.png` reference. CPU temperature is discovered by the `coretemp` hwmon name. The Waybar GPU poller is intentionally omitted so the NVIDIA GPU is not awakened every two seconds on battery.

## Validation

Run the repository test suite:

```bash
./tests/test-installer.sh
./tests/test-check-mode.sh
./tests/test-portability.sh
bash -n install.sh tests/*.sh .config/hypr/scripts/*.sh \
  .config/quickshell/hyprquickpaper/*.sh .config/waybar/scripts/*.sh
```

Native Hyprland, Quickshell, Waybar, portal, lock/logout, display, PRIME and suspend/resume checks must still be performed in a real Hyprland session. Static repository checks do not prove physical hardware behavior.

## Upstream showcase

Original showcase: <https://youtu.be/-fGqZo_W268>

Original wallpaper source: <https://wallhaven.cc/user/43pr>

This repository currently has no declared upstream software license. The fork retains upstream history and attribution; no additional upstream license is asserted here.
