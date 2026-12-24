{
  description = "Jake's system configuration";

  # Run ./install.sh for first-time macOS setup.

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Determinate Nix's nix-darwin module — handles nix-darwin interop,
    # exposes GC tuning + custom nix.conf via determinateNix options.
    # (No nixpkgs.follows — docs explicitly warn against it to keep
    # FlakeHub Cache artifacts usable.)
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    codex-cli = {
      url = "github:sadjow/codex-cli-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      determinate,
      nix-darwin,
      home-manager,
      nix-homebrew,
      nixvim,
      codex-cli,
      ...
    }:
    let
      overlays = [
        codex-cli.overlays.default
        (import ./modules/nushell-overlay.nix)
      ];
      # `nix fmt` — RFC 166 formatter wrapped in treefmt so `nix fmt .` works
      # without the "passing directories is deprecated" warning current nix emits
      # for bare pkgs.nixfmt as a formatter. nixfmt-tree is the documented
      # zero-setup wrapper for exactly this case.
      formatterFor = system: nixpkgs.legacyPackages.${system}.nixfmt-tree;
      editorsFor = pkgs: import ./modules/neovim-packages.nix { inherit pkgs nixvim; };
    in
    {

      formatter.aarch64-darwin = formatterFor "aarch64-darwin";
      formatter.x86_64-linux = formatterFor "x86_64-linux";

      # Bootstrap with the CLI from the same locked nix-darwin input.
      packages.aarch64-darwin.darwin-rebuild = nix-darwin.packages.aarch64-darwin.darwin-rebuild;
      packages.aarch64-darwin.nvim = (editorsFor nixpkgs.legacyPackages.aarch64-darwin).neovim;
      packages.aarch64-darwin.nvim-unoptimized = (editorsFor nixpkgs.legacyPackages.aarch64-darwin).neovim-unoptimized;
      checks.aarch64-darwin = import ./tests {
        system = self.darwinConfigurations.Jakes-MacBook;
        pkgs = self.darwinConfigurations.Jakes-MacBook.pkgs;
        nvim = (editorsFor nixpkgs.legacyPackages.aarch64-darwin).neovim;
      };

      darwinConfigurations."Jakes-MacBook" = nix-darwin.lib.darwinSystem {
        modules = [
          ./hosts/darwin
          determinate.darwinModules.default
          nix-homebrew.darwinModules.nix-homebrew
          home-manager.darwinModules.home-manager
          { nixpkgs.overlays = overlays; }
          ({ pkgs, ... }: {
            home-manager = {
              useGlobalPkgs = true;
              extraSpecialArgs.editors = editorsFor pkgs;
              useUserPackages = true;
              backupFileExtension = "bak";
              users.jbedm = import ./home/darwin.nix;
            };
          })
        ];
      };
    };
}
