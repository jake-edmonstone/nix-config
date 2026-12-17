# Technical Debt

Temporary workarounds and blocked updates in this configuration. Keep the
corresponding `TODO` comments in the code until each item is resolved.

## Typst docs MCP protocol stability

**Status:** On 2026-12-16, installed Codex CLI 0.177.4 and
[upstream 0.178.0](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/features/src/lib.rs)
still classified `mcp_2026_07_28` as under development and off by default.
Enabling it triggers a startup warning. The unpatched server's `typst_docs`
tool returned the official [Heading reference](https://typst.app/docs/reference/model/heading/)
with Codex 0.175.0 on 2026-12-09.

- `modules/codex.nix` enables `features.mcp_2026_07_28` and sets
  `CODEX_MCP_PROTOCOL_VERSION=2026-07-28` on the Typst server entry. See the
  [upstream conformance test](https://github.com/openai/codex/blob/rust-v0.173.0/scripts/mcp_conformance/run_codex_compliance.py).
- Once the configured Codex version supports this protocol as stable, test
  discovery and an official docs lookup again. Remove the opt-in settings only
  if no longer required, then drop this entry once Typst works without the
  startup warning. Do not suppress warnings globally.

## Sioyek macOS packaging

**Status:** As of 2026-12-16, the PR below remains open and
[nixpkgs master](https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/si/sioyek/package.nix)
still has the same resource-placement bug as the locked package. Stock Sioyek
`2.0.0-unstable-2026-11-04` installs shaders, default configs, and the
tutorial in `Contents/MacOS`, but Sioyek reads them from `Contents/Resources`.
Missing shaders leave PDF pages blank.

Upstream fix: [nixpkgs#566097: install Darwin resources into Contents/Resources](https://github.com/NixOS/nixpkgs/pull/566097).
Once this fix or an equivalent one reaches the locked nixpkgs revision, remove
the `programs.sioyek.package` override in `modules/sioyek.nix`. Verify that the
stock app renders PDFs, launches with Hyper-P, and hides when switching away.

The stock Qt wrapper previously caused AppKit to report PID `-1`. On
2026-12-09, a temporary copy with only the resource fix rendered the tutorial,
reported a valid PID to Hammerspoon 2 beta 7, and hid on the first switch to
Rex in all three trials. The unwrapping and custom `qt.conf` were removed;
verify a cold Hyper-P launch of the installed copy after switching.

## Snacks image detection in Rex

**Status:** [Snacks #3008](https://github.com/folke/snacks.nvim/issues/3008)
is open as of 2026-12-16. It requests standalone PNG support; verify inline
images separately. Neither upstream nor either installed copy recognizes Rex.

Snacks' supported-terminal table does not include Rex, so it reports missing
Kitty graphics support and cannot select inline Unicode-placeholder rendering.
Rex supports both capabilities: [maintainer confirmation](https://discord.com/channels/1546797889009881158/1565841234893733959).
A separate [large-image rendering bug](https://discord.com/channels/1546797889009881158/1567145399859544156)
was marked completed on 2026-11-03.

- `config/nvim/lua/config/ui.lua` and `config/nvim-old/lua/plugins/editor.lua`
  set `SNACKS_GHOSTTY=true` only when
  `TERM_PROGRAM=rex`. This is the
  [documented environment-detection override](https://github.com/folke/snacks.nvim/blob/main/docs/image.md),
  applied inside Neovim, not a global change to terminal identity. It selects
  both graphics and placeholder support; `image.force` alone would not enable
  inline rendering.
- The health check also unconditionally looks for a `kitty`, `wezterm`, or
  `ghostty` executable. That error can remain despite working images; do not
  install an unused terminal just to silence it. Detection will report Ghostty
  while the override is active.
- Upstream: [Snacks terminal detection](https://github.com/folke/snacks.nvim/blob/main/lua/snacks/image/terminal.lua).
- Once the installed Snacks version recognizes Rex natively, remove the
  override and its `TODO`. Restart Neovim in Rex and verify `:checkhealth snacks`,
  an image-file preview, and inline images before removing this entry.

## Remote sudo in Rex

**Status:** Both `nh darwin switch` and `sudo -v` stalled without a terminal
prompt in remote Rex sessions. macOS logged a request for biometric interaction.
The Mac may be presenting a local Touch ID dialog that the remote client cannot see.

- Upstream: [macOS password fallback request](https://discord.com/channels/1546797889009881158/1569896777014968474)
  (deferred) and [remote authentication from iOS](https://discord.com/channels/1546797889009881158/1569450541036216330)
  (active).
- On 2026-12-16, the stall recurred with Touch ID enabled and
  `pam_reattach` disabled in `hosts/darwin/default.nix`. SecurityAgent started
  alongside `sudo`, and `sudo -A -v` also stalled before the helper appeared.
- After a candidate fix, run `sudo -k -v` in separate local and remote Rex
  tabs. Confirm local Touch ID still works and remote authentication succeeds
  without anyone at the Mac before removing this entry.

## Local Neovim resume in Rex

**Status:** As of 2026-12-16, native OSC 7577 support is still pending in
[neovim/neovim#42995](https://github.com/neovim/neovim/issues/42995).

The issue discussion points to work after 0.13, not a release commitment.
The related [terminal-state PR](https://github.com/neovim/neovim/pull/41399)
does not replace the local OSC 7577 bridge.

The `lua/config/rex_resume.lua` bridges in `config/nvim` and `config/nvim-old`
write private, per-instance layout snapshots and report `nvim -S <snapshot>`
and `nvim-old -S <snapshot>`, respectively. `config/rex/init.lua` restricts
each command to its own `osc7577` directory under the editor's state directory.
LazyVim's Persistence sessions remain separate. The snapshots do not store
unsaved text or restart terminal jobs, and are not automatically pruned.

Once native support is in the configured Neovim build, verify in an isolated
Rex server that separate panes resume twice with their own layouts and a
deliberate quit does not reopen Neovim. Then remove the local bridge and
replace or remove the Rex rule as required by the native implementation.

## Rex Timewarrior status integration

**Status:** Blocked by missing custom status-widget support in Rex as of
2026-12-16.

The former tmux status line displayed the active Timewarrior tag and current
interval duration, refreshed every five seconds. The native Rex
setup has no equivalent persistent status display. Rex's program-status
protocol is not a general-purpose replacement for a configurable status bar.

- Upstream: [UI Modification Hooks](https://discord.com/channels/1546797889009881158/1567573986416656404),
  an active request for custom status text, colors, and Lua-driven UI modules.
- Related: [Widgets?](https://discord.com/channels/1546797889009881158/1565714558062952459),
  a request for persistent custom widgets across tabs and panes. Rex deferred
  it on 2026-10-30 and mentioned future plans without giving a timeline.
- No workaround is installed: avoid nesting tmux solely for its status line
  or dedicating a Rex pane to a timer. The tmux module and its status helper
  have been removed as part of the migration to Rex; Timewarrior remains installed.
- Revisit when Rex supports custom status widgets. Add a native display of
  the active tag and elapsed time, with no idle polling when practical, then
  remove this entry after verifying start/stop updates and refresh cost.

## Rex last-used session shortcut

**Status:** As of 2026-12-16, the request below remains active. Cmd-L still
uses Lua because Rex lacks a native equivalent of tmux's `switch-client -l`.

- [Last used session](https://discord.com/channels/1546797889009881158/1575442023828426884)
  tracks native support and includes the community workaround: look up a
  different session with `focus_history.reverse` and select it in the client.
- This uses server-side pane focus, not the client's session-view history.
  It can miss a session that was viewed without focusing a pane and does not
  track switches between servers. `session.previous` follows sidebar order.
- Once Rex has a native last-used-session action, bind it in `config/rex/init.lua`
  and remove the custom action and its `TODO`. Verify that repeat presses toggle
  between the last two sessions, including after switching via the sidebar.
