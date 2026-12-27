# NixOS Installation Guide (Windows Dual-Boot + Limine + Secure Boot)

Complete step-by-step guide to preparing the disk and installing NixOS using this repository (`thinkpad` / `dell`) **without data loss and without touching existing Windows partitions**.

For a concise command-only reference, see [install-cheatsheet.txt](./install-cheatsheet.txt).

---

## Target Partition Layout

NixOS uses a **dedicated 2 GiB EFI System Partition (`/boot`)** instead of sharing the small Windows ESP. **Limine** chainloads Windows directly from the Windows ESP by its `PARTUUID` — the Windows ESP is never mounted in NixOS.

```text
/dev/nvme0n1 (GPT)
├── p1  Windows ESP (vfat, ~260M)          <- UNTOUCHED (referenced in Limine by PARTUUID)
├── p2  Microsoft Reserved (MSR, 16M)      <- UNTOUCHED
├── p3  Windows C: (NTFS / BitLocker)      <- shrunk beforehand in Windows
├── p5  NixOS ESP (/boot, vfat, 2G)        <- NEW (Limine + kernels + Secure Boot)
├── p6  NixOS LUKS2 (cryptroot, remaining) <- NEW
│   └── LVM VG: nixos-vg
│       ├── LV: swap (16G)                 <- swap (alongside 50% zramSwap)
│       └── LV: root (100%FREE, Btrfs)
│           ├── @       -> /               (compress=zstd, noatime, Snapper)
│           ├── @home   -> /home           (compress=zstd, noatime, Snapper)
│           └── @nix    -> /nix            (compress=zstd, noatime)
└── p4  Windows Recovery (WinRE_DRV)       <- UNTOUCHED (usually at the end of the disk)
```

> **Note:** Partition numbers (`p1`, `p5`, `p6`) vary across machines — always verify them with `lsblk` before formatting anything.

---

## 1. Prepare Windows (Before Booting the Live ISO)

1. **Back up your BitLocker recovery key** (if BitLocker is enabled on `C:`).
   - Enrolling custom Secure Boot keys (`Setup Mode` + `sbctl enroll-keys`) changes TPM PCR7, which causes Windows to **prompt once for the 48-digit BitLocker recovery key** on the next boot.
   - Retrieve it from your Microsoft account or via an elevated PowerShell:
     ```powershell
     manage-bde -protectors -get C:
     ```
2. **Disable Fast Startup:**
   - Control Panel -> Power Options -> *Choose what the power buttons do* -> uncheck **Turn on fast startup** (or in elevated PowerShell: `powercfg /h off`).
3. **Free up space for NixOS in Windows:**
   - Open **Disk Management** (`diskmgmt.msc`).
   - Right-click `C:` -> **Shrink Volume** (e.g., by `200000` MB ≈ 200 GiB).
   - Leave the freed space as **Unallocated** — do not create partitions from Windows.

---

## 2. BIOS / UEFI Preparation

1. Enter BIOS/UEFI setup (ThinkPad: `F1`, Dell: `F2`).
2. **Disable Secure Boot** temporarily so the NixOS Live ISO can boot.
   - You can also switch Secure Boot to **Setup Mode** (*Reset to Setup Mode* / *Clear all Secure Boot keys*) now, or do it right before step 10.
   - *ThinkPad:* avoid clearing the entire TPM ("Clear Security Chip") to preserve Windows keys.
3. Ensure the system boots in **UEFI-only** mode (no Legacy/CSM).
4. Save and boot the **NixOS Live ISO** (Minimal or Graphical) in UEFI mode.

---

## 3. Boot Live ISO & Inspect Disks

Switch to `root` and verify UEFI mode:

```bash
sudo -i
loadkeys pl

# Must print "UEFI OK" — if not, reboot the USB in UEFI mode!
[ -d /sys/firmware/efi/efivars ] && echo "UEFI OK" || echo "ERROR: Legacy BIOS mode!"
```

Connect to the network (if on Wi-Fi):

```bash
nmtui
ping -c 2 nixos.org
```

Inspect the current disk layout:

```bash
lsblk -o NAME,SIZE,FSTYPE,PARTTYPENAME,LABEL,PARTLABEL,PARTUUID
```

Identify:
- your target disk (usually `/dev/nvme0n1`),
- the existing **Windows ESP** (e.g. `/dev/nvme0n1p1`, ~100–260M, `vfat`, `EFI System`) — **do not touch it; you only need its `PARTUUID`**.

---

## 4. Partitioning (Without Touching Windows)

Open `cfdisk` on the target disk:

```bash
cfdisk /dev/nvme0n1
```

Inside the **`Free space`** region, create **two new partitions** (do not modify or delete any existing Windows partition):

1. **NixOS `/boot` (dedicated ESP):**
   - `New` -> size: `2G`
   - `Type` -> **`EFI System`** (required for UEFI & Limine)
2. **NixOS encrypted container (LUKS2):**
   - `New` -> size: remaining free space (`Enter`)
   - `Type` -> **`Linux filesystem`** (default)
3. Select **`Write`**, type `yes`, then **`Quit`**.

Verify the exact partition paths and export helper variables (adjust numbers and `HOST` for your machine):

```bash
lsblk -o NAME,SIZE,FSTYPE,PARTTYPENAME,LABEL,PARTUUID

export HOST="thinkpad"              # thinkpad | dell (or a new host)
export WIN_ESP="/dev/nvme0n1p1"     # existing Windows ESP — DO NOT FORMAT!
export BOOT_PART="/dev/nvme0n1p5"   # new 2G partition (EFI System)
export LUKS_PART="/dev/nvme0n1p6"   # new LUKS partition (Linux filesystem)
```

---

## 5. Formatting, LUKS2, LVM & Btrfs

### 5.1. Dedicated ESP (`/boot`)

```bash
mkfs.vfat -F 32 "$BOOT_PART"
```

### 5.2. LUKS2 Container (`cryptroot`)

```bash
cryptsetup luksFormat --type luks2 "$LUKS_PART"
cryptsetup open "$LUKS_PART" cryptroot
```

### 5.3. LVM (`nixos-vg`: `swap` + `root`)

The names `nixos-vg`, `swap`, and `root` must match this repository's configuration.

```bash
pvcreate /dev/mapper/cryptroot
vgcreate nixos-vg /dev/mapper/cryptroot

lvcreate -L 16G -n swap nixos-vg
mkswap /dev/nixos-vg/swap

lvcreate -l 100%FREE -n root nixos-vg
```

### 5.4. Btrfs & Subvolumes (`@`, `@home`, `@nix`)

The `@`, `@home`, and `@nix` subvolumes match the mount layout and Snapper configuration (`modules/snapper.nix`).

```bash
mkfs.btrfs /dev/nixos-vg/root

mount /dev/nixos-vg/root /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@nix
umount /mnt
```

### 5.5. Mount Target Filesystems

> **Important:** Mount only the NixOS filesystems (`/`, `/home`, `/nix`, `/boot`) and swap. **Do not** mount the Windows ESP (`$WIN_ESP`).

```bash
mount -o subvol=@,compress=zstd,noatime /dev/nixos-vg/root /mnt
mkdir -p /mnt/{home,nix,boot}
mount -o subvol=@home,compress=zstd,noatime /dev/nixos-vg/root /mnt/home
mount -o subvol=@nix,compress=zstd,noatime /dev/nixos-vg/root /mnt/nix
mount -o fmask=0077,dmask=0077 "$BOOT_PART" /mnt/boot
swapon /dev/mapper/nixos--vg-swap
```

---

## 6. Clone the Flake & Update Host Identifiers

The repository lives at `/home/krystian/nixos` (configured in `programs.nh.flake` in `modules/nix-settings.nix`).

```bash
mkdir -p /mnt/home/krystian
nix-shell -p git --run "git clone https://github.com/krycha1248/nixos-config.git /mnt/home/krystian/nixos"
```

### 6.1. Generate `hardware-configuration.nix`

```bash
nixos-generate-config --root /mnt
cp /mnt/etc/nixos/hardware-configuration.nix "/mnt/home/krystian/nixos/hosts/$HOST/hardware-configuration.nix"
rm -rf /mnt/etc/nixos
```

> **Note:** Btrfs mount options (`compress=zstd,noatime`) and `/boot` masks (`fmask=0077,dmask=0077`) are already enforced globally in `modules/common.nix`.

### 6.2. Update UUIDs in `hosts/$HOST/default.nix`

Print the two required identifiers:

```bash
echo "LUKS UUID (cryptroot):       $(blkid -s UUID -o value "$LUKS_PART")"
echo "Windows ESP PARTUUID (guid): $(blkid -s PARTUUID -o value "$WIN_ESP")"
```

Edit `/mnt/home/krystian/nixos/hosts/$HOST/default.nix` and update both entries:

```nix
  boot.loader.limine.extraEntries = ''
    /Windows
      protocol: efi
      path: guid(<WINDOWS_ESP_PARTUUID>):/EFI/Microsoft/Boot/bootmgfw.efi
  '';

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/<LUKS_UUID>";
    allowDiscards = true;
  };
```

> **Adding a brand-new host** (other than `thinkpad` or `dell`):
> 1. Copy `hosts/thinkpad` to `hosts/$HOST` and adjust `networking.hostName` and hardware settings.
> 2. Register `nixosConfigurations.<name> = mkHost "<name>" ./hosts/<name>;` in `flake.nix`.
> 3. **Stage new files in Git**, otherwise Nix Flakes will ignore them:
>    ```bash
>    nix-shell -p git --run "git -C /mnt/home/krystian/nixos add ."
>    ```

---

## 7. Generate Secure Boot Keys (BEFORE `nixos-install`)

Because `modules/boot.nix` enables `boot.loader.limine.secureBoot.enable = true` (without `autoGenerateKeys`), Limine's installer requires `/mnt/var/lib/sbctl/keys` to **already exist during `nixos-install`**, otherwise installation fails.

Generate the keys from the Live ISO and copy them into `/mnt`:

```bash
nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#sbctl --command sh -c '
  sbctl create-keys
  mkdir -p /mnt/var/lib
  cp -a /var/lib/sbctl /mnt/var/lib/sbctl
'
```

*(If you have a backup of existing `sbctl` keys for this machine, restore your `/var/lib/sbctl` directory into `/mnt/var/lib/sbctl` instead.)*

---

## 8. Install NixOS

```bash
nixos-install --root /mnt --flake "/mnt/home/krystian/nixos#$HOST"
```

You will be prompted to set the `root` password at the end of installation.

---

## 9. Set User Password & Fix Repo Ownership

`modules/users.nix` intentionally does not hardcode passwords for `krystian` or `guest`. Set the user password and fix ownership of the cloned repository before rebooting:

```bash
nixos-enter --root /mnt
# Inside the chroot:
passwd krystian
# passwd guest   # optional
chown -R krystian:users /home/krystian/nixos
exit
```

Unmount cleanly and reboot (remove the Live ISO USB):

```bash
umount -R /mnt
swapoff /dev/mapper/nixos--vg-swap
vgchange -an nixos-vg
cryptsetup close cryptroot
reboot
```

On boot, you should see the **Limine** menu (with NixOS and `/Windows`), followed by the LUKS passphrase prompt (Plymouth) and **SDDM**.

---

## 10. Enable Secure Boot (Preserving Windows)

1. Reboot into **BIOS/UEFI**.
2. Put Secure Boot into **Setup Mode** (*Reset to Setup Mode* / *Clear all Secure Boot keys*), save, and boot into NixOS.
3. In NixOS, enroll the keys and re-sign Limine:

   ```bash
   sudo sbctl status
   # Verify: Setup Mode: Enabled

   # CRITICAL for Windows dual-boot & OEM hardware:
   #   --microsoft        -> keeps Microsoft certificates for Windows / BitLocker
   #   --firmware-builtin -> keeps vendor firmware certificates (Lenovo/Dell/Option ROMs)
   sudo sbctl enroll-keys --microsoft --firmware-builtin

   # Re-install and sign Limine (with enrollConfig = true)
   sudo nixos-rebuild boot --flake "/home/krystian/nixos#$(hostname)"

   # Verify all EFI binaries on /boot are signed
   sudo sbctl verify
   ```

4. Reboot into **BIOS/UEFI** and turn **Secure Boot ON (Enabled)**.
5. Verify both **NixOS** (`sudo sbctl status` -> `Secure Boot: Enabled`) and **`/Windows`** from the Limine menu.
   - On the first Windows boot after enabling custom Secure Boot keys, enter your saved BitLocker recovery key once; subsequent boots will proceed normally.

---

## 11. Post-Install Checklist

- **BorgBackup (`modules/borgbackup.nix`):**
  Restore the root-only key directory:
  ```bash
  sudo install -d -m 0700 -o root -g root /etc/borg-backup
  # Place inside /etc/borg-backup/ (chmod 600):
  #   passphrase
  #   id_ed25519
  #   known_hosts
  ```
  Restore user files via `sudo borgctl list` / `sudo borgctl extract`.
- **Fingerprint Reader (`modules/desktop/fprintd.nix`):**
  ```bash
  fprintd-enroll
  ```
- **Bitwarden & SSH Agent (`home/krystian.nix`):**
  Sign in to Bitwarden Desktop and enable **SSH Agent** (`~/.bitwarden-ssh-agent.sock`) and system authentication unlock (biometrics via Polkit).
- **NetBird (`modules/networking.nix`):**
  Connect via `netbird up` or the NetBird UI.
- **Snapper (`modules/snapper.nix`):**
  `root` and `home` configs are provisioned automatically — verify with `sudo snapper list-configs`.
- **Daily Rebuilds (`modules/nix-settings.nix`):**
  ```bash
  nh os switch
  ```

---

## 12. Rescue / Chroot (From Live ISO)

If you ever need to repair the system or bootloader from a Live ISO:

```bash
sudo -i
export HOST="thinkpad"              # thinkpad | dell
export BOOT_PART="/dev/nvme0n1p5"   # verify with lsblk!
export LUKS_PART="/dev/nvme0n1p6"

cryptsetup open "$LUKS_PART" cryptroot
vgchange -ay nixos-vg

mount -o subvol=@,compress=zstd,noatime /dev/nixos-vg/root /mnt
mount -o subvol=@home,compress=zstd,noatime /dev/nixos-vg/root /mnt/home
mount -o subvol=@nix,compress=zstd,noatime /dev/nixos-vg/root /mnt/nix
mount -o fmask=0077,dmask=0077 "$BOOT_PART" /mnt/boot
swapon /dev/mapper/nixos--vg-swap

nixos-enter --root /mnt
# Inside the chroot:
nixos-rebuild boot --flake "/home/krystian/nixos#$HOST"
exit

umount -R /mnt
swapoff /dev/mapper/nixos--vg-swap
vgchange -an nixos-vg
cryptsetup close cryptroot
reboot
```
