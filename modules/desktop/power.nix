{ lib, ... }:

{
  # ------------------------------------------------------------
  # Power management: TLP-only approach (simplified, no conflicts)
  # ------------------------------------------------------------

  # TLP is enabled only here; host-specific TLP overrides (if any) are removed
  # to avoid double-application. TLP handles autosuspend, runtime PM, and
  # power-profile switching consistently.

  services.tlp = {
    enable = true;
    # pd.enable omitted — we do not run tlp-pd alongside power-profiles-daemon.

    settings = {
      # Auto-switch profiles on AC/battery changes.
      TLP_AUTO_SWITCH = 1;

      # Balanced on AC, power-saver on battery.
      TLP_PROFILE_AC = "BAL";
      TLP_PROFILE_BAT = "SAV";

      # CPU performance/policy per power source.
      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_SAV = "power";

      # Boost control.
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 1;
      CPU_BOOST_ON_SAV = 0;

      CPU_HWP_DYN_BOOST_ON_AC = 1;
      CPU_HWP_DYN_BOOST_ON_BAT = 1;
      CPU_HWP_DYN_BOOST_ON_SAV = 0;

      # Intel iGPU power profile.
      INTEL_GPU_POWER_PROFILE_ON_AC = "base";
      INTEL_GPU_POWER_PROFILE_ON_BAT = "power_saving";
      INTEL_GPU_POWER_PROFILE_ON_SAV = "power_saving";

      # Platform profile (Dell: "quiet"; Thinkpad handled elsewhere via udev).
      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "balanced";

      # Wi-Fi power save.
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = "off";

      # PCIe ASPM: conservative on AC, powersave on battery.
      PCIE_ASPM_ON_AC = "default";
      PCIE_ASPM_ON_BAT = "powersave";

      # Runtime PM: on AC, auto on battery.
      RUNTIME_PM_ON_AC = "on";
      RUNTIME_PM_ON_BAT = "auto";

      # Battery charge thresholds (75-80% window extends lifespan when docked).
      START_CHARGE_THRESH_BAT0 = 75;
      STOP_CHARGE_THRESH_BAT0 = 80;

      # USB exclude list: audio, BTUSB, phone, printer.
      USB_EXCLUDE_AUDIO = 1;
      USB_EXCLUDE_BTUSB = 1;
      USB_EXCLUDE_PHONE = 1;
      USB_EXCLUDE_PRINTER = 1;
    };
  };

  # Encrypted swap inside LUKS (same LVM path on both dell and thinkpad)
  boot.resumeDevice = "/dev/mapper/nixos--vg-swap";

  # UPower: basic monitoring, hibernate via policy.
  services.upower = {
    enable = true;
    usePercentageForPolicy = true;
    percentageLow = 20;
    percentageCritical = 10;
    percentageAction = 5;
    criticalPowerAction = "Hibernate";
  };

  # Polkit rule for UPower profile switching from user sessions.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.UPower.PowerProfiles.switch-profile" && subject.isInGroup("users")) {
        return polkit.Result.YES;
      }
    });
  '';
}
