{ pkgs, nixvim }:
let
  inherit (pkgs) lib;
  cfg = ../config/nvim;
  theme = import ../theme.nix;
  optionalPlugin = plugin: {
    inherit plugin;
    optional = true;
  };
  # On Darwin, clangd comes from Apple's toolchain and project environments
  # provide clang-format. Linux has no Apple toolchain, so add clang-tools to
  # the wrapper PATH there.
  extraPackages =
    (with pkgs; [
      typescript-language-server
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
      statix
    ])
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.clang-tools ];

  # Keep the wrapper from rewriting PATH once per tool on every launch.
  tools = pkgs.buildEnv {
    name = "neovim-tools";
    paths = extraPackages;
    pathsToLink = [ "/bin" ];
  };

  themeLua = ''
    vim.g.theme_mode = ${builtins.toJSON theme.mode}
    vim.g.theme = vim.json.decode([==[${builtins.toJSON theme.palette}]==])
  '';
  plugins = with pkgs.vimPlugins; [
    # TODO: restore plain mini-nvim when nixpkgs-unstable reaches 0.19.0.
    (mini-nvim.overrideAttrs (final: _: {
      version = "0.19.0";
      name = "vimplugin-mini.nvim-${final.version}";
      src = pkgs.fetchFromGitHub {
        owner = "nvim-mini";
        repo = "mini.nvim";
        tag = "v${final.version}";
        hash = "sha256-gNo7kIfRKtPPrehBPpp+7AV4pojbH+CgcQ0o400aEHk=";
      };
    }))
    snacks-nvim
    which-key-nvim
    trouble-nvim
    todo-comments-nvim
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
        fish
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
        python
        query
        regex
        scss
        svelte
        toml
        tsx
        typescript
        typst
        vim
        vimdoc
        vue
        xml
        yaml
      ]
    ))
  ];
in
{
  neovim = nixvim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.makeNixvimWithModule {
    inherit pkgs;
    module = {
      withRuby = false;
      withPython3 = false;
      withNodeJs = false;
      withPerl = false;
      extraPackages = [ tools ];
      extraPlugins = plugins;
      extraConfigLua = themeLua + builtins.readFile (cfg + "/init.lua");
      extraFiles = lib.genAttrs [ "lua" "after" "queries" ] (name: {
        source = cfg + "/${name}";
      });
      performance = {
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
}
