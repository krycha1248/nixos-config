{
  description = "Krystian's NixOS configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland-macos-zoom = {
      url = "github:aastrand/hyprland-macos-zoom";
      flake = false;
    };

    hyprcapture = {
      url = "github:gfhdhytghd/HyprCapture";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      stylix,
      nix-index-database,
      ...
    }@inputs:

    let
      system = "x86_64-linux";

      unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };

      mkHost =
        name: hostPath:
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            host = name;
            inherit unstable;
          };

          modules = [
            { nixpkgs.hostPlatform = nixpkgs.lib.mkDefault system; }
            hostPath
            ./modules/common.nix

            stylix.nixosModules.stylix

            home-manager.nixosModules.home-manager

            {
              home-manager.extraSpecialArgs = {
                host = name;
                inherit unstable inputs;
              };

              home-manager.sharedModules = [
                stylix.homeModules.stylix
                nix-index-database.homeModules.default
              ];
            }
          ];
        };

    in
    {
      nixosConfigurations.thinkpad = mkHost "thinkpad" ./hosts/thinkpad;
      nixosConfigurations.dell = mkHost "dell" ./hosts/dell;
    };
}
