{ pkgs, ... }:

{
  networking.networkmanager = {
    enable = true;

    plugins = with pkgs; [
      networkmanager-openvpn
    ];
  };

  networking.firewall.enable = true;

  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
  };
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
