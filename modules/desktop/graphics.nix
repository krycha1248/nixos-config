{ pkgs, ... }:

{
  # Graphics configuration: 32-bit support removed (not needed for Wayland/hyprland).
  # per-host graphics (NVIDIA on Dell, i915 on Thinkpad) are configured in
  # host-specific default.nix files to avoid module-level conflicts.

  hardware.graphics = {
    enable = true;
    # enable32Bit removed — not needed for modern Wayland sessions.

    extraPackages = with pkgs; [
      # intel-media-driver removed from global module; host-specific overlays
      # provide driver packages as needed.
    ];
  };

  # libva driver set per-host; here only a safe default.
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD";
  };
}
