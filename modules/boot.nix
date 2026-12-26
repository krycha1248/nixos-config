{ pkgs, ... }:

{
  boot.kernelPackages = pkgs.linuxPackages;

  boot.loader.timeout = 5;

  boot.loader.efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };

  boot.loader.limine = {
    enable = true;
    efiSupport = true;
    enableEditor = false;
    maxGenerations = 5;

    enrollConfig = true;
    validateChecksums = true;
    panicOnChecksumMismatch = true;

    secureBoot.enable = true;

    style = {
      interface = {
        branding = "NixOS";
        helpHidden = true;
      };
    };
  };

  boot.initrd.kernelModules = [
    "i915"
  ];

  boot.plymouth = {
    enable = true;
    theme = "bgrt";
  };

  # 3 = only show critical kernel messages (panics, oopses) over the splash; errors stay in the journal.
  boot.consoleLogLevel = 3;

  boot.kernelParams = [
    "quiet"
    "vt.global_cursor_default=0"
    "systemd.show_status=false"
    "rd.systemd.show_status=false"
    "udev.log_level=3"
    "rd.udev.log_level=3"
  ];

  boot.tmp.cleanOnBoot = true;

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
  };
}
