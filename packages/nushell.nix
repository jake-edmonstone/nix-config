_final: prev:
let
  # TODO: remove once Nushell ships the repaint wakeup from reedline#1356.
  reedline = prev.fetchFromGitHub {
    owner = "nushell";
    repo = "reedline";
    rev = "7562f8995de3e1a27f00d8e9c9fbbebf53a3ea8e";
    hash = "sha256-gvpG0OivYOBXkCsD0wuKS4AJN/LfpYS+C2XK0FcqeKo=";
  };
in
{
  nushell =
    if prev.nushell.version != "0.117.0" then
      prev.lib.warn "Using stock Nushell ${prev.nushell.version}. Check whether it includes Reedline #1356 and retire the overlay if fixed. See TECH_DEBT.md." prev.nushell
    else
      prev.nushell.overrideAttrs (old: {
        preBuild = (old.preBuild or "") + ''
          cp -R ${reedline} ../reedline
          chmod -R u+w ../reedline
          # Stay on Nushell's locked SQLite bindings.
          substituteInPlace ../reedline/Cargo.toml --replace-fail '0.43.0' '0.41.1'
          substituteInPlace Cargo.toml --replace-fail 'reedline = "0.53.0"' 'reedline = { path = "../reedline" }'
          # Keep 0.117's paste semantics and set of configurable edit commands.
          substituteInPlace crates/nu-cli/src/reedline_config.rs \
            --replace-fail '=> EditCommand::PasteAtSelectionEdge {' '=> EditCommand::PasteAtSelectionEdge { select_pasted: true,' \
            --replace-fail 'Ok(ECD::ReplaceChars) | Err' 'Ok(ECD::ReplaceChars | ECD::ReplaceSelection | ECD::Repeat) | Err' \
            --replace-fail 'ECD::ReplaceChars => return None' 'ECD::ReplaceChars | ECD::ReplaceSelection | ECD::Repeat => return None'
          cargo update --offline -p reedline
        '';
      });
}
