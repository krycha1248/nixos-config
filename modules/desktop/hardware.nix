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
    "vm.swappiness" = 180;
    "vm.page-cluster" = 0;
    "kernel.sysrq" = 176;
  };
}
