{ lib, ... }:

{
  # ------------------------------------------------------------
  # Power management (TLP + tlp-pd + thermald + UPower)
  # ------------------------------------------------------------

  powerManagement.enable = true;
  services.thermald.enable = true;

  services.power-profiles-daemon.enable = false;

  services.tlp = {
    enable = true;
    pd.enable = true;

    settings = {
      # Auto-switch profiles on AC/battery changes (including across suspend),
      # while preserving manual profile overrides until the power source changes.
      TLP_AUTO_SWITCH = 1;
      TLP_PROFILE_AC = "BAL";
      TLP_PROFILE_BAT = "SAV";

      # Profiles: PRF (performance -> *_ON_AC), BAL (balanced -> *_ON_BAT), SAV (power-saver -> *_ON_SAV).
      # Because AC uses BAL (*_ON_BAT) and battery uses SAV (*_ON_SAV), tune *_ON_BAT for AC balanced use.
      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_SAV = "power";

      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 1;
      CPU_BOOST_ON_SAV = 0;

      CPU_HWP_DYN_BOOST_ON_AC = 1;
      CPU_HWP_DYN_BOOST_ON_BAT = 1;
      CPU_HWP_DYN_BOOST_ON_SAV = 0;

      INTEL_GPU_POWER_PROFILE_ON_AC = "base";
      INTEL_GPU_POWER_PROFILE_ON_BAT = "base";
      INTEL_GPU_POWER_PROFILE_ON_SAV = "power_saving";

      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "balanced";
      PLATFORM_PROFILE_ON_SAV = lib.mkDefault "low-power";

      # Keep Wi-Fi responsive in BAL (used on AC) and avoid power-save dropouts.
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = "off";

      # Keep PCIe ASPM conservative on AC/balanced (safe for USB-C/DP docks),
      # enable deep ASPM savings in power-saver mode.
      PCIE_ASPM_ON_AC = lib.mkDefault "default";
      PCIE_ASPM_ON_BAT = lib.mkDefault "default";
      PCIE_ASPM_ON_SAV = lib.mkDefault "powersupersave";

      RUNTIME_PM_ON_AC = lib.mkDefault "on";
      RUNTIME_PM_ON_BAT = lib.mkDefault "auto";

      # Battery charge thresholds (extends battery lifespan when docked / on AC)
      START_CHARGE_THRESH_BAT0 = lib.mkDefault 75;
      STOP_CHARGE_THRESH_BAT0 = lib.mkDefault 80;

      # Protect peripherals from USB autosuspend.
      USB_EXCLUDE_AUDIO = 1;
      USB_EXCLUDE_BTUSB = 1;
      USB_EXCLUDE_PHONE = 1;
      USB_EXCLUDE_PRINTER = 1;
    };
  };

  # Encrypted swap inside LUKS (same LVM path on both dell and thinkpad)
  boot.resumeDevice = "/dev/mapper/nixos--vg-swap";

  services.upower = {
    enable = true;
    usePercentageForPolicy = true;
    percentageLow = 20;
    percentageCritical = 10;
    percentageAction = 5;
    criticalPowerAction = "Hibernate";
  };

  # Allow switching power profiles from systemd --user services (e.g. Quickshell),
  # which run outside the active logind seat scope.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.UPower.PowerProfiles.switch-profile" && subject.isInGroup("users")) {
        return polkit.Result.YES;
      }
    });
  '';
}
