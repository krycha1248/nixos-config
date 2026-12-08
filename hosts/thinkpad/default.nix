{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # ------------------------------------------------------------
  # Hostname
  # ------------------------------------------------------------

  networking.hostName = "thinkpad";


  # ------------------------------------------------------------
  # LUKS
  # ------------------------------------------------------------

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/91957a49-7d61-40b5-80fe-caf8a2e35a13";
    allowDiscards = true;
  };

  # ------------------------------------------------------------
  # Power management is handled by the global power.nix module
  # (TLP with consolidated settings). No duplicate TLP settings here.
  # ------------------------------------------------------------
  # ThinkPad S5 poweroff-to-reboot loop workaround:
  # Prevents the firmware from reboots instead of shutting down
  # when S5 (soft off) state is involved. Required for modern ThinkPad
  # firmware versions.
  services.tlp.settings = {
    RUNTIME_PM_ON_AC = "on";
    RUNTIME_PM_ON_BAT = "on";
    AHCI_RUNTIME_PM_ON_AC = "on";
    AHCI_RUNTIME_PM_ON_BAT = "on";
    PCIE_ASPM_ON_SAV = "default";
    WOL_DISABLE = "N";
    USB_AUTOSUSPEND = 0;
  };

  # ------------------------------------------------------------
  # Graphics: Intel i915 for Wayland/hyprland
  # ------------------------------------------------------------

  # The Zen kernel (linuxPackages_zen) with i915 loaded in initrd
  # (managed by modules/boot.nix) provides KMS modesetting out of the box.
  # Ensure the Intel media driver tools are available for VA/API acceleration.
  environment.systemPackages = with pkgs; [
    pkgs.intel-media-driver
  ];
}
