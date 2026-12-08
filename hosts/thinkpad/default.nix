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
  # Power management quirks (Intel Core Ultra ThinkPad)
  # ------------------------------------------------------------

  # Prevent S5 poweroff-to-reboot loop triggered by TLP putting PCIe/AHCI/NIC/USB
  # controllers into runtime suspend or deep ASPM on modern ThinkPad firmware.
  services.tlp.settings = {
    RUNTIME_PM_ON_AC = "on";
    RUNTIME_PM_ON_BAT = "on";
    AHCI_RUNTIME_PM_ON_AC = "on";
    AHCI_RUNTIME_PM_ON_BAT = "on";
    PCIE_ASPM_ON_SAV = "default";
    WOL_DISABLE = "N";
    USB_AUTOSUSPEND = 0;
  };
}
