{ pkgs, ... }:

{
  # Intel iGPU early KMS + VA-API hardware video acceleration.
  boot.initrd.kernelModules = [
    "i915"
  ];

  hardware.graphics.extraPackages = with pkgs; [
    intel-media-driver
    vpl-gpu-rt
  ];

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD";
  };
}
