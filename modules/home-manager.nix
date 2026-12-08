{ ... }:

{
  home-manager.useUserPackages = true;

  # Stylix's Home Manager module defines `nixpkgs.overlays`, which requires
  # `useGlobalPkgs = false`.
  home-manager.useGlobalPkgs = false;

  home-manager.users.krystian = {
    imports = [
      ../home/krystian.nix
    ];

    nixpkgs.config.allowUnfree = true;
  };

  home-manager.users.guest = {
    imports = [
      ../home/guest.nix
    ];

    nixpkgs.config.allowUnfree = true;
  };

  # Workaround for nix-community/home-manager#10203:
  # Prevent dconf activation at boot (without XDG_RUNTIME_DIR) from spawning
  # gvfsd-fuse and leaving a dead ~/.gvfs FUSE mount.
  systemd.services."home-manager-krystian".environment = {
    GIO_USE_VFS = "local";
    GVFS_DISABLE_FUSE = "1";
  };

  systemd.services."home-manager-guest".environment = {
    GIO_USE_VFS = "local";
    GVFS_DISABLE_FUSE = "1";
  };
}
