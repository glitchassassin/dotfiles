{
  description = "Portable NixOS devbox built from these dotfiles";

  # Prebuilt binaries for the llm-agents packages (codex and t3code are
  # otherwise compiled from source).
  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Updated daily, so it tracks upstream releases of the agent CLIs much more
    # closely than nixpkgs. Deliberately not following our nixpkgs so we get the
    # exact builds in the numtide binary cache.
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      mkHost =
        system: hostModule:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            { nixpkgs.hostPlatform = system; }
            inputs.disko.nixosModules.disko
            inputs.home-manager.nixosModules.home-manager
            ./nix/modules/devbox.nix
            ./nix/modules/disk.nix
            hostModule
          ];
        };

      # The installer runs on the ISO's own architecture and offers the hosts
      # built for it.
      installer =
        system:
        import ./nix/install.nix {
          inherit self;
          pkgs = nixpkgs.legacyPackages.${system};
          hosts = nixpkgs.lib.filterAttrs (
            _: host: host.pkgs.stdenv.hostPlatform.system == system
          ) self.nixosConfigurations;
        };
      linuxSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      # From the NixOS installer ISO (see README):
      #   sudo nix run github:glitchassassin/dotfiles#install -- desktop
      packages = nixpkgs.lib.genAttrs linuxSystems (system: {
        install = installer system;
      });

      nixosConfigurations = {
        utm = mkHost "aarch64-linux" ./nix/hosts/utm.nix; # testing on the Mac
        desktop = mkHost "x86_64-linux" ./nix/hosts/hyperv.nix;
        nas = mkHost "x86_64-linux" ./nix/hosts/truenas.nix;
        vps = mkHost "x86_64-linux" ./nix/hosts/vps.nix;
      };

      # Standalone Home Manager on the Mac:
      #   home-manager switch --flake ~/repos/dotfiles#jon@macbook
      homeConfigurations."jon@macbook" = inputs.home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          system = "aarch64-darwin";
          config.allowUnfree = true;
        };
        extraSpecialArgs = { inherit inputs; };
        modules = [
          ./nix/home
          ./nix/home/darwin.nix
        ];
      };
    };
}
