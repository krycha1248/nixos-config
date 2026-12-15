{ ... }:

{
  # ------------------------------------------------------------
  # Fingerprint reader (shared service, Polkit & PAM policy)
  # Host-specific TOD drivers (e.g. Broadcom on Dell) live under hosts/<name>.
  # ------------------------------------------------------------

  services.fprintd.enable = true;
  security.polkit.enable = true;

  # Allow fprintd verify for processes spawned from systemd --user (such as
  # quickshell-lock launched by hypridle.service), which run outside the active
  # logind seat scope and otherwise fail Polkit's allow_active check.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "net.reactivated.fprint.device.verify" && subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';

  security.pam.services = {
    sudo.fprintAuth = true;
    # sddm includes login via `auth substack login`, so fprintAuth must be
    # disabled on login as well to avoid fingerprint prompts at the login manager.
    login.fprintAuth = false;
    polkit-1.fprintAuth = true;
    sddm.fprintAuth = false;
    # quickshell-lock runs fprintd-verify in parallel with PAM password auth;
    # enabling pam_fprintd here would cause both to fight over Claim() on the sensor.
    quickshell-lock.fprintAuth = false;
  };
}
