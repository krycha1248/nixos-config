# NixOS Configuration

Personal, flake-based **NixOS** and **Home Manager** configuration powering my laptops with a custom **Hyprland + Quickshell** desktop, dynamic **Material You** theming, **Limine + Secure Boot**, **LUKS2 + LVM + Btrfs**, and automated backups.

## Hosts

| Host | Hardware | Highlights |
| --- | --- | --- |
| `thinkpad` | Lenovo ThinkPad E14 Gen 6 | Intel Core Ultra 125U (Meteor Lake) + Intel NPU, TLP battery thresholds (80–90%) & race-to-idle tuning, Windows dual-boot |
| `dell` | Dell Latitude 5421 | Intel Tiger Lake-H + NVIDIA MX450 (PRIME offload with D3cold runtime suspend & S0ix), Broadcom ControlVault 3 fingerprint driver, Windows dual-boot |

## Highlights

- **Wayland Desktop (Hyprland + Quickshell)**
  - **Hyprland** (UWSM-managed) configured in Lua (`hyprland.lua`) with plugins: `hypr-dynamic-cursors`, `hyprland-macos-zoom`, and `HyprCapture`.
  - **Custom Quickshell UI** (`home/config/quickshell` & `quickshell-lock`): top bar, control center, app launcher, wallpaper picker, notifications, media/calendar/clipboard/emoji popups, window switcher, shortcuts overlay, power menu, desktop clock, and lockscreen.
  - **Dynamic Theming**: **Matugen** + **Stylix** generate dark Material You palettes from the active wallpaper across Quickshell, GTK3/GTK4, Qt, Kitty, Hyprland, and dynamically recolored `Papirus-Matugen` folder icons, while the transparent top bar and desktop clock automatically adapt their contrast to light or dark wallpapers.
  - **Custom SDDM Wayland Theme**: minimal frosted-glass greeter running on KWin Wayland.
  - **Desktop Utilities**: region OCR screenshots (`tesseract` `pol+eng` + `HyprCapture`), unified internal backlight + external DDC/CI monitor brightness & audio OSD (`osd-control`), `hypridle`, `hyprpaper`, and `hyprsunset`.
- **Boot, Security & Storage**
  - **Limine** UEFI bootloader with **Secure Boot** (`sbctl`, config enrollment, checksum validation) and clean Windows dual-boot via a dedicated NixOS ESP (`/boot`).
  - **Full-Disk Encryption**: **LUKS2** (`cryptroot`) -> **LVM** (`nixos-vg`: `swap` + `root`) -> **Btrfs** subvolumes (`@`, `@home`, `@nix` with `compress=zstd,noatime`) alongside `zramSwap`.
  - **Snapshots & Backups**: **Snapper** timeline snapshots for `/` and `/home`, monthly Btrfs scrub, and daily encrypted **BorgBackup** over SSH with desktop notifications (`borgctl`).
  - **Auth & Networking**: `fprintd` fingerprint auth (`sudo`, Polkit, Bitwarden unlock), **Bitwarden SSH Agent**, **NetBird** VPN, private LAN Root CA, DNS-over-TLS, and TCP BBR.
- **Virtualisation, Gaming & Dev**
  - Rootless **Docker** (with weekly automated prune timer), **libvirt/KVM** (`qemu_kvm` + `swtpm` + `virt-manager`), **Steam** + GameMode, **OBS Studio**, **Zsh** + Powerlevel10k, **Kitty**, and **nh** for rebuilds and GC.

## Repository Structure

```text
.
├── flake.nix                  # Flake inputs (nixos-26.11, unstable, home-manager, stylix, etc.) & host builder
├── hosts/
│   ├── thinkpad/              # ThinkPad E14 Gen 6 configuration & hardware config
│   └── dell/                  # Dell Latitude 5421 configuration & hardware config
├── modules/                   # System-level NixOS modules
│   ├── boot.nix               # Limine, Secure Boot, Plymouth, kernel params
│   ├── borgbackup.nix         # Automated BorgBackup + desktop notifications + borgctl
│   ├── snapper.nix            # Btrfs Snapper policies for / and /home
│   ├── networking.nix         # NetworkManager, NetBird, BBR, resolved, LAN Root CA
│   ├── nix-settings.nix       # Flakes, substituters, nh, nix-ld
│   ├── profiles/              # Form-factor profiles (laptop.nix with TLP/lid, desktop.nix with PPD)
│   ├── hardware/              # Composable hardware modules (intel-cpu, intel-gpu, nvidia-prime, fprintd)
│   └── desktop/               # Hyprland/SDDM, audio, generic graphics, hardware, virt, gaming, etc.
├── home/                      # Home Manager modules & dotfiles
│   ├── krystian.nix           # Primary user profile
│   ├── guest.nix              # Minimal guest profile
│   ├── desktop/               # Hyprland Lua/scripts, Stylix/GTK/Qt theming, Matugen wallpaper pipeline
│   ├── programs/              # CLI, devops, git, vim, zsh, desktop/media/gaming/android apps
│   ├── services/              # User systemd services (desktop daemons, flake update notifier)
│   └── config/                # Quickshell QML, Hyprland Lua, Matugen templates, Kitty, Wallpapers
├── certs/                     # Trusted LAN Root CA certificate
├── INSTALL.md                 # Full dual-boot installation & Secure Boot guide
└── install-cheatsheet.txt      # Concise command reference for Live ISO install & rescue
```

## Usage

### Rebuilding the System

This configuration uses [`nh`](https://github.com/nix-community/nh) pointing to `/home/krystian/nixos`:

```bash
nh os switch
```

Or using `nixos-rebuild` directly:

```bash
sudo nixos-rebuild switch --flake /home/krystian/nixos#thinkpad   # or #dell
```

### Updating Flake Inputs

```bash
nix flake update --flake /home/krystian/nixos
nh os switch
```

### Fresh Installation (Dual-Boot with Windows)

See **[INSTALL.md](./INSTALL.md)** for the complete step-by-step installation guide (preserving Windows & BitLocker, LUKS2 + LVM + Btrfs setup, Limine + Secure Boot enrollment, and post-install checklist), or **[install-cheatsheet.txt](./install-cheatsheet.txt)** for a quick command reference.
