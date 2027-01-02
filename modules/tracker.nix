{
  pkgs,
  dataHome ? null,
}:
pkgs.writeShellScriptBin "tracker" ''
  ${pkgs.lib.optionalString (
    dataHome != null
  ) "export XDG_DATA_HOME=${pkgs.lib.escapeShellArg dataHome}"}
  exec ${pkgs.python3}/bin/python3 -BS ${../config/tracker}/cli.py "$@"
''
