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

    extraConfig = ''
      quiet: yes
    '';

    # Minimal systemd-boot-like theme (pure black, monochrome text)
    style = {
      wallpapers = [ ];
      backdrop = "000000";

      interface = {
        branding = "";
        helpHidden = true;
      };

      graphicalTerminal = {
        margin = 20;
        font.scale = "2x2";
        background = "000000";
        foreground = "cccccc";
        brightBackground = "000000";
        brightForeground = "ffffff";
        palette = "000000;aa0000;00aa00;aa5500;0000aa;aa00aa;aaaaaa;cccccc";
        brightPalette = "555555;ff5555;55ff55;ffff55;5555ff;ff55ff;ffffff;ffffff";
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
