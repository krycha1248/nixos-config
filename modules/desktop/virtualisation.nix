{ lib, pkgs, ... }:

{
  # ------------------------------------------------------------
  # Docker & Virtualbox
  # ------------------------------------------------------------

  virtualisation.docker.rootless = {
    enable = true;
    setSocketVariable = true;
  };

  virtualisation.virtualbox.host.enable = true;
  virtualisation.virtualbox.host.enableExtensionPack = true;

  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      swtpm.enable = true;
    };
  };

  systemd.services.libvirtd.serviceConfig.SuccessExitStatus = [ 1 ];

  systemd.user.services.docker.unitConfig.ConditionUser = lib.mkForce "krystian";

  programs.virt-manager.enable = true;
}
