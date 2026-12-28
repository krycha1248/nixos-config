{ ... }:

{
  # ------------------------------------------------------------
  # Desktop profile (power-profiles-daemon without laptop TLP/battery quirks)
  # ------------------------------------------------------------

  services.tlp.enable = false;
  services.power-profiles-daemon.enable = true;

  # Useful for wireless peripherals / UPS battery reporting without laptop critical shutdowns.
  services.upower.enable = true;
}
