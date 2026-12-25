{ pkgs, editor }:
let
  ts = pkgs.tree-sitter;
in
assert pkgs.lib.assertMsg (
  ts.version == "0.27.1"
) "Review the private Tree-sitter query analysis cache for ${ts.version}, or use nvim-unoptimized.";
pkgs.runCommand "nvim-query-cache"
  {
    nativeBuildInputs = [
      pkgs.stdenv.cc
      pkgs.darwin.sigtool
    ];
    passthru.unoptimized = editor;
    meta = editor.meta // {
      mainProgram = "nvim";
    };
  }
  ''
    # Run the stock editor first so we can analyze its exact merged queries at
    # build time instead of walking the grammar on every cold editor launch.
    export HOME="$TMPDIR" NVIM_LOG_FILE="$TMPDIR/editor.log" WORK="$PWD"
    run_lua() {
      NVIM_SCRIPT="$2" "$1/bin/nvim" --headless -n -i NONE '+luafile ${../run.lua}' +cquit
    }
    run_lua ${editor} ${./discover.lua}
    cp -R ${ts.src}/lib lib
    chmod -R u+w lib
    flags="-std=c11 -O3 -fvisibility=hidden -DNDEBUG -I. -Ilib/src -Ilib/include"
    generate() {
      $CC $flags ${./generate.c} "$@" -o gen
      while read -r lang parser name; do
        ./gen "$parser" "tree_sitter_$lang" "$name"
      done < manifest
    }
    generate > lib/src/data.h
    cp ${./cache.h} lib/src/cache.h
    substituteInPlace lib/src/query.c \
      --replace-fail 'TSQuery *ts_query_new(' $'#include "cache.h"\nTSQuery *ts_query_new(' \
      --replace-fail 'if (!ts_query__analyze_patterns(self, error_offset))' 'if (!replay(self, source, source_len) && !ts_query__analyze_patterns(self, error_offset))'
    # Require a hit for every query and compare all replayed fields with stock.
    generate -DREQUIRE_HIT > replayed.h
    cmp lib/src/data.h replayed.h
    wc -l manifest

    # Relink only this editor. Other consumers of Tree-sitter keep the stock library.
    mkdir -p $out/{bin,libexec/bin}
    ln -s ${editor}/{lib,share,rplugin.vim} "$out/"
    ln -s ${editor}/bin/nixvim-print-init "$out/bin/"
    dylib="$out/libexec/bin/ts.dylib"
    $CC $flags -dynamiclib lib/src/lib.c -o "$dylib"
    exe=$(cat executable)
    old=$(otool -L "$exe" | awk '/libtree-sitter/ {print $1}')
    [[ "$old" == ${ts.lib}/lib/libtree-sitter.*.dylib ]]
    cp "$exe" $out/libexec/bin/nvim
    chmod u+w $out/libexec/bin/nvim
    install_name_tool -change "$old" "$dylib" $out/libexec/bin/nvim
    codesign -f -s - $out/libexec/bin/nvim
    ln -s "$(dirname "$(dirname "$exe")")"/{lib,share} "$out/libexec/"
    cp ${editor}/bin/nvim $out/bin/nvim
    substituteInPlace $out/bin/nvim --replace-fail "$exe" "$out/libexec/bin/nvim"
    generate -DCHECK_API "$old" > stock.api
    generate -DCHECK_API "$dylib" > cached.api
    cmp stock.api cached.api
    run_lua "$out" ${./verify.lua}
  ''
