{ pkgs, nixvim }:
let
  inherit (pkgs) lib;
  cfg = ../config/nvim;
  theme = import ../theme.nix;
  optionalPlugin = plugin: {
    inherit plugin;
    optional = true;
  };
  # LSP servers + formatters, declared declaratively instead of mason.
  # Mason re-installs these into ~/.local/share/nvim-old/mason/bin at runtime,
  # hooks lspconfig on BufReadPre (~15-22 ms), and creates a supplementary
  # PATH. Managing them via nix puts them on nvim's wrapper PATH directly
  # and lets the mason plugins be disabled (see config/nvim-old/lua/plugins/lang.lua).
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
      typstyle # conform.nvim formatter for typst (LazyVim typst extra)
      tectonic # modern LaTeX engine (~80 MB vs texlive's ~4 GB)
      mermaid-cli # mmdc — Mermaid diagrams
      vscode-langservers-extracted # json/html/css/eslint LSPs (unrelated to VSCode at runtime)
      # LazyVim lang.nix extra expects all three: nil_ls (LSP), nixfmt (formatter
      # via conform.nvim), statix (linter via nvim-lint). flake's `nix fmt` uses
      # nixfmt-tree which wraps the same nixfmt binary, so output is identical.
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
  oldNeovim = pkgs.wrapNeovimUnstable pkgs.neovim-unwrapped {
    plugins = [ ];
    wrapRc = false;
    wrapperArgs = [
      "--prefix"
      "PATH"
      ":"
      "${tools}/bin"
      "--add-flags"
      "--cmd 'luafile ${pkgs.writeText "nvim-theme.lua" themeLua}'"
    ];
  };
  plugins = with pkgs.vimPlugins; [
    mini-nvim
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
  inherit oldNeovim;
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
