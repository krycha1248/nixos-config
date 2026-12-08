{ pkgs, config, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # ------------------------------------------------------------
  # Hostname
  # ------------------------------------------------------------

  networking.hostName = "dell";

  # ------------------------------------------------------------
  # LUKS
  # ------------------------------------------------------------

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/49db567b-8214-493e-9441-1db4fd04b5d8";
    allowDiscards = true;
  };

  # ------------------------------------------------------------
  # NVIDIA / Intel hybrid graphics
  # ------------------------------------------------------------

  services.xserver.videoDrivers = [
    "nvidia"
  ];

  hardware.nvidia = {
    # NVIDIA MX450 / Turing
    # Use proprietary NVIDIA driver rather than nouveau.
    open = false;

    # Required for PRIME / Wayland.
    modesetting.enable = true;

    # nvidia-settings is an X11-only GUI tool; nvidia-smi stays available via the driver package.
    nvidiaSettings = false;

    # Use NVIDIA driver matching the running kernel.
    package = config.boot.kernelPackages.nvidiaPackages.stable;

    # Allow the NVIDIA GPU to power down when unused.
    powerManagement.enable = true;
    powerManagement.finegrained = true;

    # Intel = primary GPU
    # NVIDIA = PRIME offload GPU
    prime = {
      offload.enable = true;
      offload.enableOffloadCmd = true;

      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };

  # Enable S0ix power management on MX450 so the GPU enters low power during s2idle suspend.
  boot.extraModprobeConfig = ''
    options nvidia NVreg_EnableS0ixPowerManagement=1
  '';

  # Dell Latitude 5421 firmware exposes `cool quiet balanced performance` (no `low-power`).
  # Also exclude the Broadcom ControlVault 3 fingerprint sensor from TLP USB autosuspend.
  services.tlp.settings = {
    PLATFORM_PROFILE_ON_SAV = "quiet";
    USB_DENYLIST = "0a5c:5843";
  };

  # ------------------------------------------------------------
  # Fingerprint reader
  # ------------------------------------------------------------

  services.fprintd = {
    enable = true;
    tod = {
      enable = true;
      driver = pkgs.libfprint-2-tod1-broadcom;
    };
  };

  # Prevent USB autosuspend from wedging the Broadcom ControlVault 3 sensor.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0a5c", ATTR{idProduct}=="5843", ATTR{power/control}="on"
  '';

  # Allow fprintd verify for processes spawned from systemd --user (such as
  # quickshell-lock launched by hypridle.service), which run outside the active
  # logind seat scope and otherwise fail Polkit's allow_active check.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "net.reactivated.fprint.device.verify" && subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';


  # ------------------------------------------------------------
  # Fingerprint authentication
  # ------------------------------------------------------------

  security.pam.services = {
    sudo.fprintAuth = true;
    # sddm includes login via `auth substack login`, so fprintAuth must be
    # disabled on login as well to avoid fingerprint prompts at the login manager.
    login.fprintAuth = false;
    polkit-1.fprintAuth = true;
    sddm.fprintAuth = false;
    # quickshell-lock runs fprintd-verify in parallel with PAM password auth;
    # enabling pam_fprintd here would cause both to fight over Claim() on the sensor.
    quickshell-lock.fprintAuth = false;
  };
}
