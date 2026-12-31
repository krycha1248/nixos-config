{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/profiles/laptop.nix
    ../../modules/hardware/intel-cpu.nix
    ../../modules/hardware/intel-gpu.nix
    ../../modules/hardware/nvidia-prime.nix
    ../../modules/hardware/fprintd.nix
  ];

  # ------------------------------------------------------------
  # Hostname
  # ------------------------------------------------------------

  networking.hostName = "dell";

  # ------------------------------------------------------------
  # Bootloader (Windows on separate ESP nvme0n1p1)
  # ------------------------------------------------------------

  boot.loader.limine.extraEntries = ''
    /Windows
      protocol: efi
      path: guid(2d84f2f6-8f39-4404-81aa-d1c090199723):/EFI/Microsoft/Boot/bootmgfw.efi
  '';

  # ------------------------------------------------------------
  # LUKS
  # ------------------------------------------------------------

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/49db567b-8214-493e-9441-1db4fd04b5d8";
    allowDiscards = true;
  };

  # ------------------------------------------------------------
  # NVIDIA / Intel hybrid graphics (Tiger Lake-H + MX450)
  # Shared PRIME offload, D3cold, S0ix, and nvidia-offload live in modules/hardware/nvidia-prime.nix.
  # ------------------------------------------------------------

  hardware.nvidia.prime = {
    intelBusId = "PCI:0:2:0";
    nvidiaBusId = "PCI:1:0:0";
  };

  # All display connectors (eDP-1, DP-*, HDMI-*) are wired to the Intel iGPU, so restrict
  # Hyprland (aquamarine) and its clients to the iGPU. Otherwise Hyprland/hyprpaper keep the
  # MX450 render node open and the dGPU never runtime-suspends. `nvidia-offload` still works.
  # AQ_DRM_DEVICES is colon-separated, so a stable udev symlink is used instead of by-path.
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel-igpu"
  '';

  environment.sessionVariables = {
    AQ_DRM_DEVICES = "/dev/dri/intel-igpu";
  };

  # Dell Latitude 5421 firmware exposes `cool quiet balanced performance` (no `low-power`).
  # Keep Broadcom ControlVault 3 fingerprint sensor out of TLP USB autosuspend (TLP
  # otherwise overwrites the udev rule back to `auto` on boot/resume/power changes),
  # and keep NVIDIA MX450 (01:00.0) out of TLP runtime PM so NVIDIA's finegrained D3cold rule stays active.
  services.tlp.settings = {
    PLATFORM_PROFILE_ON_SAV = "quiet";
    CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
    USB_DENYLIST = "0a5c:5843";
    RUNTIME_PM_DENYLIST = "01:00.0";
  };

  # ------------------------------------------------------------
  # Fingerprint reader driver (Broadcom ControlVault 3)
  # Shared fprintd service, Polkit rule, and PAM policy live in modules/hardware/fprintd.nix.
  # ------------------------------------------------------------

  services.fprintd.tod = {
    enable = true;
    driver = pkgs.libfprint-2-tod1-broadcom;
  };
}
