{ lib, pkgs, ... }:

{
  # ------------------------------------------------------------
  # Desktop modules
  # ------------------------------------------------------------

  imports = [
    ./desktop/hyprland.nix
    ./desktop/audio.nix
    ./desktop/graphics.nix
    ./desktop/gaming.nix
    ./desktop/hardware.nix
    ./desktop/fprintd.nix
    ./desktop/power.nix
    ./desktop/bluetooth.nix
    ./desktop/printing.nix
    ./desktop/thunar.nix
    ./desktop/mime.nix
    ./desktop/obs.nix
    ./desktop/virtualisation.nix
    ./system-packages.nix
    ./boot.nix
    ./networking.nix
    ./users.nix
    ./home-manager.nix
    ./nix-settings.nix
    ./borgbackup.nix
    ./snapper.nix
  ];

  # ------------------------------------------------------------
  # Locale / keyboard / timezone
  # ------------------------------------------------------------

  time.timeZone = "Europe/Warsaw";

  i18n.defaultLocale = "en_GB.UTF-8";

  console.keyMap = "pl";

  console = {
    font = "ter-v24n";

    packages = with pkgs; [
      terminus_font
    ];
  };

  # ------------------------------------------------------------
  # Others
  # ------------------------------------------------------------
  services.dbus.implementation = "broker";

  documentation.man.cache.enable = true;

  services.journald.settings.Journal.SystemMaxUse = "500M";

  systemd.coredump.settings.Coredump.MaxUse = "200M";

  systemd.settings.Manager.DefaultTimeoutStopSec = "15s";

  fileSystems."/".options = [ "compress=zstd" "noatime" ];
  fileSystems."/home".options = [ "compress=zstd" "noatime" ];
  fileSystems."/nix".options = [ "compress=zstd" "noatime" ];
  fileSystems."/efi".options = lib.mkForce [ "fmask=0077" "dmask=0077" ];
  fileSystems."/boot".options = lib.mkForce [ "fmask=0077" "dmask=0077" ];

  services.udev.extraRules = ''
    # Wszystkie urządzenia Keychron (Keychron Launcher / WebHID)
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3434", MODE="0660", GROUP="users", TAG+="uaccess"
  '';

  system.stateVersion = "26.05";
}
