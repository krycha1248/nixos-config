{ pkgs, ... }:

{
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;

    extraConfig.pipewire."99-input-denoising" = {
      "context.modules" = [
        # 1. WebRTC Acoustic Echo Cancellation (removes speaker bleed from mic)
        # Registered as a WirePlumber Smart Filter so it transparently wraps the
        # active default physical microphone without creating routing loops.
        {
          name = "libpipewire-module-echo-cancel";
          args = {
            "library.name" = "aec/libspa-aec-webrtc";
            "monitor.mode" = true;
            "audio.rate" = 48000;
            "audio.channels" = 2;
            "audio.position" = [ "FL" "FR" ];
            "aec.args" = {
              "webrtc.gain_control" = true;
              "webrtc.extended_filter" = true;
              "webrtc.noise_suppression" = false;
              "webrtc.voice_detection" = false;
            };
            "capture.props" = {
              "node.name" = "capture.echo_cancel";
              "node.passive" = true;
            };
            "source.props" = {
              "node.name" = "filter.echo_cancel_source";
              "node.description" = "Echo Cancel (Smart Filter)";
              "filter.smart" = true;
              "filter.smart.name" = "filter.echo-cancel";
              "filter.smart.after" = [ "filter.rnnoise" ];
            };
          };
        }

        # 2. RNNoise AI noise suppression (stereo) chained after AEC via Smart Filters:
        # Physical Mic -> AEC (FL, FR) -> RNNoise (FL, FR) -> Recording App
        {
          name = "libpipewire-module-filter-chain";
          args = {
            "node.description" = "Clean Microphone (AEC + RNNoise)";
            "media.name" = "Clean Microphone (AEC + RNNoise)";
            "filter.graph" = {
              nodes = [
                {
                  type = "ladspa";
                  name = "rnnoise";
                  plugin = "${pkgs.rnnoise-plugin}/lib/ladspa/librnnoise_ladspa.so";
                  label = "noise_suppressor_stereo";
                  control = {
                    "VAD Threshold (%)" = 50.0;
                    "VAD Grace Period (ms)" = 200;
                    "Retroactive VAD Grace (ms)" = 0;
                  };
                }
              ];
              inputs = [ "rnnoise:Input (L)" "rnnoise:Input (R)" ];
              outputs = [ "rnnoise:Output (L)" "rnnoise:Output (R)" ];
            };
            "capture.props" = {
              "node.name" = "capture.rnnoise_source";
              "node.passive" = true;
              "audio.rate" = 48000;
              "audio.channels" = 2;
              "audio.position" = [ "FL" "FR" ];
            };
            "playback.props" = {
              "node.name" = "filter.rnnoise_source";
              "media.class" = "Audio/Source";
              "audio.rate" = 48000;
              "audio.channels" = 2;
              "audio.position" = [ "FL" "FR" ];
              "filter.smart" = true;
              "filter.smart.name" = "filter.rnnoise";
              "filter.smart.before" = [ "filter.echo-cancel" ];
            };
          };
        }
      ];
    };
  };
}
