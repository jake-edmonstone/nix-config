{
  config,
  lib,
  pkgs,
  ...
}:

let
  theme = import ../theme.nix;
  nvim = config.programs.neovim;
  optionalPlugin = plugin: {
    inherit plugin;
    optional = true;
  };
  lab = pkgs.wrapNeovimUnstable nvim.package {
    wrapRc = false;
    wrapperArgs = [
      "--prefix"
      "PATH"
      ":"
      (lib.makeBinPath (nvim.extraPackages ++ [ pkgs.typescript-language-server ]))
    ];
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
  };
in

{
  programs.neovim = {
    enable = true;
    defaultEditor = true;

    # Keep ~/.config/nvim fully owned by our own repo. Without this,
    # programs.neovim writes an init.lua (provider disables) into
    # .config/nvim/init.lua, which collides with our whole-dir symlink.
    # sideloadInitLua = true skips writing init.lua and passes the same
    # content via `--cmd 'lua dofile(...)'` (additive, doesn't shadow ours).
    sideloadInitLua = true;

    # Make the rebuild-selected palette available before the mutable config's
    # init.lua runs. JSON is decoded at startup to avoid maintaining a second
    # Lua copy of the palette.
    initLua = ''
      vim.g.theme_mode = ${builtins.toJSON theme.mode}
      vim.g.theme = vim.json.decode([==[${builtins.toJSON theme.palette}]==])
    '';

    # LSP servers + formatters, declared declaratively instead of mason.
    # Mason re-installs these into ~/.local/share/nvim/mason/bin at runtime,
    # hooks lspconfig on BufReadPre (~15-22 ms), and creates a supplementary
    # PATH. Managing them via nix puts them on nvim's wrapper PATH directly
    # and lets the mason plugins be disabled (see config/nvim/lua/plugins/lang.lua).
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

  };

  # Deploy entire nvim config as a mutable symlink (instant edits, lazy.nvim can write lockfile)
  xdg.configFile."nvim".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/nvim";

  xdg.configFile."nvim-lab".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/nvim-lab";
  home.packages = [
    (pkgs.writeShellScriptBin "nvim-lab" ''
      export NVIM_APPNAME=nvim-lab
      exec ${lab}/bin/nvim --cmd "luafile ${pkgs.writeText "lab-theme.lua" nvim.initLua}" "$@"
    '')
  ];
}
