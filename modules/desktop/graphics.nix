{ ... }:

{
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Used by HyprCapture as the default hardware-accelerated backend for fullscreen/region recordings.
  programs.gpu-screen-recorder.enable = true;
}
