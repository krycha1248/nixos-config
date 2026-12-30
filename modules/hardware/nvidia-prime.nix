{ config, lib, pkgs, ... }:

{
  # ------------------------------------------------------------
  # NVIDIA / Intel hybrid graphics (PRIME offload + D3cold + S0ix)
  # Host-specific Bus IDs (hardware.nvidia.prime.intelBusId / nvidiaBusId)
  # and udev iGPU symlink rules live under hosts/<name>.
  # ------------------------------------------------------------

  # Enable S0ix power management so the dGPU enters low power during s2idle suspend.
  boot.extraModprobeConfig = ''
    options nvidia NVreg_EnableS0ixPowerManagement=1
  '';

  services.xserver.videoDrivers = [
    "nvidia"
  ];

  hardware.nvidia = {
    # Use proprietary NVIDIA driver rather than nouveau.
    open = lib.mkDefault false;

    # Required for PRIME / Wayland.
    modesetting.enable = true;

    # nvidia-settings is an X11-only GUI tool; nvidia-smi stays available via the driver package.
    nvidiaSettings = false;

    # Use NVIDIA driver matching the running kernel.
    package = config.boot.kernelPackages.nvidiaPackages.stable;

    # Allow the NVIDIA GPU to power down when unused.
    powerManagement.enable = true;
    powerManagement.finegrained = true;

    prime = {
      offload.enable = true;
      # Provided below with __EGL_VENDOR_LIBRARY_FILENAMES override so the desktop
      # session can keep EGL on Mesa (allowing dGPU D3cold suspend) while
      # `nvidia-offload` still routes both GLX/Vulkan and EGL apps to NVIDIA.
      offload.enableOffloadCmd = false;
    };
  };

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "nvidia-offload" ''
      export __NV_PRIME_RENDER_OFFLOAD=1
      export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
      export __GLX_VENDOR_LIBRARY_NAME=nvidia
      export __VK_LAYER_NV_optimus=NVIDIA_only
      export __EGL_VENDOR_LIBRARY_FILENAMES="/run/opengl-driver/share/glvnd/egl_vendor.d/10_nvidia.json:/run/opengl-driver-32/share/glvnd/egl_vendor.d/10_nvidia.json"
      exec "$@"
    '')
  ];

  environment.sessionVariables = {
    # Prevent libglvnd from loading 10_nvidia.json in Hyprland/hyprpaper/Chrome,
    # which otherwise keeps /dev/nvidia0 open and blocks dGPU D3cold runtime suspend.
    # Vulkan ICDs are left unfiltered so Vulkan/DXVK/Proton games auto-select the discrete GPU.
    __EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json:/run/opengl-driver-32/share/glvnd/egl_vendor.d/50_mesa.json";
  };
}
