{ lib, pkgs, ... }:

{
  # ------------------------------------------------------------
  # Docker & libvirt / KVM
  # ------------------------------------------------------------

  virtualisation.docker.rootless = {
    enable = true;
    setSocketVariable = true;
  };

  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      swtpm.enable = true;
    };
  };

  # Treat libvirtd idle timeout exit (code 1) as success so systemd does not mark it failed.
  systemd.services.libvirtd.serviceConfig.SuccessExitStatus = [ 1 ];

  systemd.user.services.docker.unitConfig.ConditionUser = lib.mkForce "krystian";

  # Weekly cleanup of dangling images, stopped containers, unused networks, and build cache (>7d)
  # for rootless Docker (virtualisation.docker.autoPrune only targets root Docker).
  systemd.user.services.docker-prune = {
    description = "Prune unused rootless Docker resources";
    after = [ "docker.service" ];
    requires = [ "docker.service" ];
    unitConfig.ConditionUser = "krystian";
    serviceConfig = {
      Type = "oneshot";
      Environment = "DOCKER_HOST=unix://%t/docker.sock";
      ExecStart = "${pkgs.docker}/bin/docker system prune --force --filter until=168h";
    };
  };

  systemd.user.timers.docker-prune = {
    description = "Weekly rootless Docker prune";
    unitConfig.ConditionUser = "krystian";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "weekly";
      Persistent = true;
      RandomizedDelaySec = "1h";
    };
  };

  programs.virt-manager.enable = true;
}
