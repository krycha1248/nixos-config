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
  # Kernel & Thermal management (Tiger Lake-H)
  # ------------------------------------------------------------

  services.thermald.enable = true;

  # Enable GuC/HuC firmware & SLPC frequency management on Tiger Lake iGPU
  boot.kernelParams = [
    "i915.enable_guc=3"
  ];

  # Enable S0ix power management on MX450 so the GPU enters low power during s2idle suspend.
  boot.extraModprobeConfig = ''
    options nvidia NVreg_EnableS0ixPowerManagement=1
  '';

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

  # All display connectors (eDP-1, DP-*, HDMI-*) are wired to the Intel iGPU, so restrict
  # Hyprland (aquamarine) and its clients to the iGPU. Otherwise Hyprland/hyprpaper keep the
  # MX450 render node open and the dGPU never runtime-suspends. `nvidia-offload` still works.
  # AQ_DRM_DEVICES is colon-separated, so a stable udev symlink is used instead of by-path.
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel-igpu"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0a5c", ATTR{idProduct}=="5843", ATTR{power/control}="on"
  '';

  environment.sessionVariables.AQ_DRM_DEVICES = "/dev/dri/intel-igpu";

  # Dell Latitude 5421 firmware exposes `cool quiet balanced performance` (no `low-power`).
  # Also exclude the Broadcom ControlVault 3 fingerprint sensor from TLP USB autosuspend,
  # and ensure the MX450 dGPU (01:00.0) always enters D3cold runtime suspend even on AC (BAL).
  services.tlp.settings = {
    PLATFORM_PROFILE_ON_SAV = "quiet";
    CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
    RUNTIME_PM_ENABLE = "01:00.0";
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

  # (USB autosuspend for the Broadcom ControlVault 3 sensor is disabled in the udev rules above.)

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