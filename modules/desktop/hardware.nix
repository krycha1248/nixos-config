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

  # earlyoom disabled: TLP + zRAM + swappiness provide sufficient OOM protection.
  services.earlyoom = {
    enable = false;
  };

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    # 25% of total memory — sufficient with tuned swappiness; avoids
    # excessive memory pressure on low-RAM systems.
    memoryPercent = 25;
  };

  # Sane swappiness: 30 is a safe default that balances RAM vs swap.
  # Lower than 60 (default) but higher than 10 (too aggressive for production).
  boot.kernel.sysctl = {
    "vm.swappiness" = 30;
    "vm.page-cluster" = 0;
  };
}
