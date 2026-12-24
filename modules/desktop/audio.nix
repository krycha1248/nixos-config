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
        {
          name = "libpipewire-module-echo-cancel";
          args = {
            "library.name" = "aec/libspa-aec-webrtc";
            "monitor.mode" = true;
            "aec.args" = {
              "webrtc.gain_control" = true;
              "webrtc.extended_filter" = true;
              "webrtc.noise_suppression" = false;
              "webrtc.voice_detection" = false;
            };
            "capture.props" = {
              "node.name" = "capture.echo_cancel";
              "node.passive" = true;
              "audio.rate" = 48000;
            };
            "source.props" = {
              "node.name" = "echo_cancel_source";
              "node.description" = "Echo Cancel (Intermediate)";
              "audio.rate" = 48000;
              "priority.session" = 1;
              "priority.driver" = 1;
            };
          };
        }

        # 2. RNNoise AI noise suppression chained after AEC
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
                  label = "noise_suppressor_mono";
                  control = {
                    "VAD Threshold (%)" = 50.0;
                    "VAD Grace Period (ms)" = 200;
                    "Retroactive VAD Grace (ms)" = 0;
                  };
                }
              ];
            };
            "capture.props" = {
              "node.name" = "capture.rnnoise_source";
              "target.object" = "echo_cancel_source";
              "node.dont-fallback" = true;
              "node.passive" = true;
              "audio.rate" = 48000;
            };
            "playback.props" = {
              "node.name" = "rnnoise_source";
              "media.class" = "Audio/Source";
              "audio.rate" = 48000;
              "priority.session" = 2500;
            };
          };
        }
      ];
    };
  };
}
