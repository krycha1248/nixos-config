{ lib, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # Keep strict mount permissions on /efi until ThinkPad is migrated off dual-ESP /efi mount.
  fileSystems."/efi".options = lib.mkForce [ "fmask=0077" "dmask=0077" ];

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
  # Power management quirks & tuning (ThinkPad E14 Gen 6 - Meteor Lake)
  # ------------------------------------------------------------

  services.tlp.settings = {
    # Meteor Lake (Core Ultra 125U) is more efficient with short turbo bursts ("race-to-idle")
    # constrained by EPP = "power" rather than hard-disabling CPU boost.
    CPU_BOOST_ON_SAV = 1;

    # Prevent S5 poweroff-to-reboot loop on modern ThinkPad firmware without sacrificing
    # battery life across the entire PCIe/USB subsystem.
    AHCI_RUNTIME_PM_ON_AC = "on";
    AHCI_RUNTIME_PM_ON_BAT = "on";
    WOL_DISABLE = "N";
    START_CHARGE_THRESH_BAT0 = 80;
    STOP_CHARGE_THRESH_BAT0 = 90;
  };
}
