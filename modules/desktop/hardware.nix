{ pkgs, ... }:

{
  services.fwupd.enable = true;

  services.udisks2.enable = true;

  services.smartd = {
    enable = true;
    notifications.systembus-notify.enable = true;
  };

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" ];
  };

  services.fstrim.enable = true;

  # Enable /dev/i2c-* access for DDC/CI external monitor brightness control (ddcutil).
  hardware.i2c.enable = true;

  services.earlyoom = {
    enable = true;
    enableNotifications = true;
  };

  services.ananicy = {
    enable = true;
    package = pkgs.ananicy-cpp;
    rulesProvider = pkgs.ananicy-rules-cachyos;
  };

  services.irqbalance.enable = true;

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  boot.kernel.sysctl = {
    # Balanced for zram (priority 5) backed by disk swap overflow (avoid aggressive NVMe swapping)
    "vm.swappiness" = 100;
    "vm.page-cluster" = 0;
    "vm.dirty_background_bytes" = 64 * 1024 * 1024;
    "vm.dirty_bytes" = 256 * 1024 * 1024;
    "kernel.sysrq" = 176;
  };

  # Allow switching power profiles (tlp-pd on laptops / power-profiles-daemon on desktops)
  # from systemd --user services (e.g. Quickshell), which run outside the active logind seat scope.
  security.polkit.enable = true;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.UPower.PowerProfiles.switch-profile" && subject.isInGroup("users")) {
        return polkit.Result.YES;
      }
    });
  '';
}
