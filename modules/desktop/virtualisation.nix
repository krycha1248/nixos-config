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

  # On Linux 6.12+, kvm-intel enters VMX root mode at boot by default, which blocks
  # VirtualBox from starting VMs (VERR_VMX_IN_VMX_ROOT_MODE). Deferring VMXON until
  # a KVM guest actually starts lets both libvirtd/KVM and VirtualBox coexist.
  boot.kernelParams = [
    "kvm.enable_virt_at_load=0"
  ];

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
