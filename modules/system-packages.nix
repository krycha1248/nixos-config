{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    sbctl
    killall
    cifs-utils
    curl
    nettools
    bind.dnsutils
    wget
    usbutils
    unzip
    zip
    _7zz
    alsa-utils

    # Installed system-wide so polkitd discovers share/polkit-1/actions/com.bitwarden.Bitwarden.policy
    # required for "Unlock with system authentication" (fingerprint via fprintd).
    bitwarden-desktop
  ];
}
