{ pkgs, ... }:

{
  networking.networkmanager = {
    enable = true;

    plugins = with pkgs; [
      networkmanager-openvpn
    ];
  };

  networking.firewall.enable = true;
  services.resolved = {
    enable = true;
    # Avahi handles mDNS (.local) for printing/scanning; disable resolved's mDNS responder to avoid port 5353 conflicts.
    settings.Resolve.MulticastDNS = "false";
  };

  security.pki.certificateFiles = [
    ../certs/wlodek-lan-root-ca.crt
  ];

  services.netbird.clients.wt0 = {
    ui.enable = true;
    port = 51821;
  };
}
