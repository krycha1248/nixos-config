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
}