{
  description = "Jake's system configuration";

  # Run ./install.sh for first-time macOS setup.

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    mcp-nixos.url = "github:utensils/mcp-nixos";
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
      mcp-nixos,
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
        (import ./packages/nushell.nix)
        (_: _: { mcp-nixos = mcp-nixos.packages.${system}.default; })
      ];
      # `nix fmt` — RFC 166 formatter wrapped in treefmt so `nix fmt .` works
      # without the "passing directories is deprecated" warning current nix emits
      # for bare pkgs.nixfmt as a formatter. nixfmt-tree is the documented
      # zero-setup wrapper for exactly this case.
      formatterFor = system: nixpkgs.legacyPackages.${system}.nixfmt-tree;
      system = "aarch64-darwin";
      host = "Jakes-MacBook";
      darwin = self.darwinConfigurations.${host};
      editors = import ./packages/neovim {
        inherit (darwin) pkgs;
        inherit nixvim;
      };
    in
    {

      formatter.${system} = formatterFor system;
      formatter.x86_64-linux = formatterFor "x86_64-linux";

      # Bootstrap with the CLI from the same locked nix-darwin input.
      packages.${system} = {
        inherit (nix-darwin.packages.${system}) darwin-rebuild;
        nvim = editors.neovim;
        nvim-unoptimized = editors.neovim-unoptimized;
      };
      checks.${system} = import ./tests {
        system = darwin;
        inherit (darwin) pkgs;
        nvim = editors.neovim;
      };

      darwinConfigurations.${host} = nix-darwin.lib.darwinSystem {
        modules = [
          ./hosts/darwin
          determinate.darwinModules.default
          nix-homebrew.darwinModules.nix-homebrew
          home-manager.darwinModules.home-manager
          { nixpkgs.overlays = overlays; }
          {
            home-manager = {
              useGlobalPkgs = true;
              extraSpecialArgs = { inherit editors; };
              useUserPackages = true;
              backupFileExtension = "bak";
              users.jbedm = import ./home/darwin.nix;
            };
          }
        ];
      };
    };
}
