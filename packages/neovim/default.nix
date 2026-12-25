{ pkgs, nixvim }:
let
  inherit (pkgs) lib;
  cfg = ../../config/nvim;
  theme = import ../../theme.nix;
  optionalPlugin = plugin: {
    inherit plugin;
    optional = true;
  };
  # On Darwin, clangd comes from Apple's toolchain and project environments
  # provide clang-format. Linux has no Apple toolchain, so add clang-tools to
  # the wrapper PATH there.
  extraPackages =
    (with pkgs; [
      tree-sitter
      lua-language-server
      stylua
      pyright
      ruff
      bash-language-server
      shellcheck
      shfmt
      tinymist
      # haskell-language-server
      websocat
      typstyle
      tectonic # modern LaTeX engine (~80 MB vs texlive's ~4 GB)
      mermaid-cli # mmdc — Mermaid diagrams
      vscode-langservers-extracted # json/html/css/eslint LSPs (unrelated to VSCode at runtime)
      nil
      nixfmt
    ])
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.clang-tools ];

  # Keep the wrapper from rewriting PATH once per tool on every launch.
  binEnv =
    name: paths:
    pkgs.buildEnv {
      inherit name paths;
      pathsToLink = [ "/bin" ];
    };

  themeLua = ''
    vim.g.theme_mode = ${builtins.toJSON theme.mode}
    vim.g.theme = vim.json.decode([==[${builtins.toJSON theme.palette}]==])
  '';
  plugins = with pkgs.vimPlugins; [
    # TODO: restore plain mini-nvim when nixpkgs-unstable reaches 0.19.0.
    (
      assert lib.assertMsg (lib.versionOlder mini-nvim.version "0.19.0")
        "Remove the mini.nvim override now that nixpkgs has caught up.";
      mini-nvim.overrideAttrs (
        final: _: {
          version = "0.19.0";
          name = "vimplugin-mini.nvim-${final.version}";
          src = pkgs.fetchFromGitHub {
            owner = "nvim-mini";
            repo = "mini.nvim";
            tag = "v${final.version}";
            hash = "sha256-gNo7kIfRKtPPrehBPpp+7AV4pojbH+CgcQ0o400aEHk=";
          };
        }
      )
    )
    snacks-nvim
    dracula-nvim
    catppuccin-nvim
    nvim-lspconfig
    conform-nvim
    autolist-nvim
    (optionalPlugin lean-nvim)
    (optionalPlugin render-markdown-nvim)
    (optionalPlugin typst-preview-nvim)
    (optionalPlugin nvim-ts-autotag)
    nvim-treesitter-context
    nvim-treesitter-textobjects
    (nvim-treesitter.withPlugins (
      p: with p; [
        bash
        c
        cpp
        css
        diff
        git_config
        git_rebase
        gitattributes
        gitcommit
        gitignore
        html
        javascript
        jsdoc
        json
        json5
        latex
        lua
        luadoc
        luap
        markdown
        markdown_inline
        nix
        nu
        python
        query
        regex
        toml
        typst
        vim
        vimdoc
        xml
        yaml
      ]
    ))
  ];
  editor = nixvim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.makeNixvimWithModule {
    inherit pkgs;
    module = {
      withRuby = false;
      withPython3 = false;
      withNodeJs = false;
      withPerl = false;
      extraPackages = [ (binEnv "neovim-tools" extraPackages) ];
      extraPlugins = plugins;
      # Keep the caller's tools first, including project overrides.
      extraPackagesAfter = [
        (binEnv "neovim-fallbacks" (
          with pkgs;
          [
            nushell
            ripgrep
            fd
            git
          ]
        ))
      ];
      extraConfigLua = themeLua + builtins.readFile (cfg + "/init.lua");
      extraFiles = lib.genAttrs [ "lua" "after" "queries" ] (name: {
        source = cfg + "/${name}";
      });
      performance = {
        # Fewer runtime paths to search; compile Lua once at build time.
        combinePlugins = {
          enable = true;
          # Snacks extends Tree-sitter queries with matching filenames.
          standalonePlugins = [ pkgs.vimPlugins.snacks-nvim ];
        };
        byteCompileLua = {
          enable = true;
          plugins = true;
          nvimRuntime = true;
        };
      };
    };
  };
in
{
  neovim = import ./treesitter-cache { inherit pkgs editor; };
  neovim-unoptimized = editor;
}
