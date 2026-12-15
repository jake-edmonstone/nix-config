# Technical Debt

Temporary workarounds and blocked updates in this configuration. Keep the
corresponding `TODO` comments in the code until each item is resolved.

## Typst docs MCP protocol stability

**Status:** Rechecked on 2026-12-09 with Codex CLI 0.175.0. The unpatched
server's `typst_docs` tool returned the official
[Heading reference](https://typst.app/docs/reference/model/heading/), but
[the protocol flag is still under development](https://github.com/openai/codex/blob/rust-v0.175.0/codex-rs/features/src/lib.rs#L1862-L1867)
and triggers a startup warning.

- `modules/codex.nix` enables `features.mcp_2026_07_28` and sets
  `CODEX_MCP_PROTOCOL_VERSION=2026-07-28` on the Typst server entry. See the
  [upstream conformance test](https://github.com/openai/codex/blob/rust-v0.173.0/scripts/mcp_conformance/run_codex_compliance.py).
- Once the configured Codex version supports this protocol as stable, test
  discovery and an official docs lookup again. Remove the opt-in settings only
  if no longer required, then drop this entry once Typst works without the
  startup warning. Do not suppress warnings globally.

## Sioyek macOS packaging

**Status:** Only the resource-placement override remains. The locked stock package,
`2.0.0-unstable-2026-11-04`, still installs shaders, default configs, and the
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

## Neovim nightly for watcher-backed autoread and multicursors

**Status:** The [Neovim 0.13.0 bump](https://github.com/NixOS/nixpkgs/pull/599971)
merged into nixpkgs `master` on 2026-12-11. As of 2026-12-13,
[`nixpkgs-unstable`](https://github.com/NixOS/nixpkgs/blob/nixpkgs-unstable/pkgs/by-name/ne/neovim-unwrapped/package.nix)
still packages 0.12.7. Watch the `nixpkgs-unstable` row in the
[PR tracker](https://nixpkgs-tracker.ocfox.me/?pr=599971) before updating the lockfile.

Neovim nightly is used so `autoread` notices external edits through file-system
watchers without custom polling autocommands. The configuration also relies on
native multicursors (the `Q` workflow and `nvim.multicursor` namespace used by
the Ctrl-L clearing binding). Both landed in
[Neovim 0.13.0](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/news.txt).

- Upstream: [neovim/neovim#37971](https://github.com/neovim/neovim/pull/37971)
- Temporary code:
  - `flake.nix`: the `neovim-nightly-overlay` input and Darwin package override.
  - `config/nvim/lua/config/options.lua`: the `autoread` dependency note.
- Once the locked nixpkgs revision packages 0.13.0 or later, verify
  external-edit autoread and native multicursor creation/clearing with the
  existing Neovim tests. Then remove the nightly input, output argument, and
  package override.
  Keep `vim.o.autoread = true`, but remove its nightly-specific comment.

## Snacks image detection in Rex

**Status:** Temporary detection override added on 2026-11-08; no Rex-specific
Snacks issue or PR was found when checked that day.

Snacks' supported-terminal table does not include Rex, so it reports missing
Kitty graphics support and cannot select inline Unicode-placeholder rendering.
Rex supports both capabilities: [maintainer confirmation](https://discord.com/channels/1546797889009881158/1565841234893733959).
A separate [large-image rendering bug](https://discord.com/channels/1546797889009881158/1567145399859544156)
was marked completed on 2026-11-03.

- Temporary code: the Snacks plugin `init` in
  `config/nvim/lua/plugins/editor.lua` sets `SNACKS_GHOSTTY=true` only when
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

## Rex scrollback restoration

**Status:** [Rex session restore](https://www.superlogical.com/rex/docs/features/session-restore)
can restart programs, but that does not restore terminal scrollback.

On 2026-12-12, an isolated Rex 1.0.2-preview.3 server restart restored the
exact saved conversation with Codex 0.177.3 using
[native OSC 7577](https://github.com/openai/codex/pull/66383) and Rex's built-in
trust rule. The detection rule in `config/rex/init.lua` also reopened plain
`lazygit` in the correct repository.

- Scrollback: [Restore sessions after a server restart](https://discord.com/channels/1546797889009881158/1565461187422846977)
  explicitly requests saving previous terminal output. Its layout portion has
  shipped; that does not mean scrollback restoration has shipped too.
- Related: [Layout restore discussion](https://discord.com/channels/1546797889009881158/1565463064038604908)
  includes community proposals for live server upgrades that preserve terminal
  connections and running processes. This is distinct from restoring after a
  reboot; it is not confirmed as implemented in Rex.
- Keep the server running to preserve live work; closing the GUI alone does
  not require restoration. Neovim has a separate local workaround below.
- Remove this entry once prior shell output survives an isolated Rex server
  restart. Do not stop the live server to test this.

## Rex Tailscale startup notification

**Status:** Saw the "Tailscale stopped" notification on Rex build 2308 after
moving to the Homebrew snapshot cask. The detail said the Rex server was not
ready for the operation.

- Upstream: [matching startup and session-restore report](https://discord.com/channels/1546797889009881158/1565463698582274128)
  is active. Reporters saw the warning while the server was starting, even
  though Rex's built-in Tailscale came up afterward. The same timing is
  plausible locally but was not confirmed in the logs. The alert does not
  establish that the standalone Tailscale app stopped.
- No workaround is configured. After a Rex update, check on the next natural
  cold start or session restore that the false alert no longer appears and
  that any configured Tailscale connections still work. Do not stop a live
  server just to test this. Remove the entry once verified.

## Local Neovim resume in Rex

**Status:** Local OSC 7577 bridge pending native support in
[neovim/neovim#42995](https://github.com/neovim/neovim/issues/42995).

The issue discussion points to work after 0.13, not a release commitment.
The related [terminal-state PR](https://github.com/neovim/neovim/pull/41399)
does not replace the local OSC 7577 bridge.

`config/nvim/lua/config/rex_resume.lua` writes private, per-instance layout
snapshots under Neovim's state directory and reports `nvim -S <snapshot>`.
`config/rex/init.lua` trusts only that command with a path under
`~/.local/state/nvim/osc7577` (or the equivalent under `XDG_STATE_HOME`).
LazyVim's Persistence sessions remain separate. The snapshots do not store
unsaved text or restart terminal jobs, and are not automatically pruned.

Once native support is in the configured Neovim build, verify in an isolated
Rex server that separate panes resume twice with their own layouts and a
deliberate quit does not reopen Neovim. Then remove the local bridge and
replace or remove the Rex rule as required by the native implementation.

## Rex Timewarrior status integration

**Status:** Blocked by missing custom status-widget support in Rex as of
2026-11-07.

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

**Status:** Ctrl-B then Shift-L uses a Lua workaround while Rex lacks a native
equivalent of tmux's `switch-client -l`.

- [Last used session](https://discord.com/channels/1546797889009881158/1575442023828426884)
  tracks native support and includes the community workaround: look up a
  different session with `focus_history.reverse` and select it in the client.
- This uses server-side pane focus, not the client's session-view history.
  It can miss a session that was viewed without focusing a pane and does not
  track switches between servers. `session.previous` follows sidebar order.
- Once Rex has a native last-used-session action, bind it in `config/rex/init.lua`
  and remove the custom action and its `TODO`. Verify that repeat presses toggle
  between the last two sessions, including after switching via the sidebar.

## Rex tab-number hints with Ctrl-B

**Status:** Rechecked on 2026-12-09. Prefix-triggered tab-number hints remain
an active feature request. No local workaround is installed.

Holding Cmd reveals Rex's tab-number hints, but they do not appear while a
tmux-style key sequence is pending. Our Ctrl-B then 1-9 bindings select tabs
through `client.tab.goto`, so it would be useful to see the corresponding
numbers immediately after pressing Ctrl-B.

- Upstream: [Consistent tab numbering](https://discord.com/channels/1546797889009881158/1566437212436955156),
  which requests showing the number legend while a key sequence is pending.
- Related: [Extend hold key number hints for windows](https://discord.com/channels/1546797889009881158/1561730133327618088)
  also discusses custom modifiers and prefix-based tab navigation.
- [Show key sequence hints](https://www.superlogical.com/rex/docs/reference/mac-settings#keyboard)
  lists possible next keys in a separate overlay; it is not a substitute for
  numbers on the actual tabs.
- Remove this entry once Ctrl-B shows numbers on the tabs matching the 1-9
  bindings and the hints disappear when the sequence ends or is cancelled.

## Interactive Brokers plugin in Codex

**Status:** On 2026-12-14, Codex Desktop and CLI 0.177.4 failed to install
the official IBKR plugin. The [bundle validator](https://github.com/openai/codex/blob/rust-v0.177.4/codex-rs/core-plugins/src/remote_bundle.rs#L697-L711)
reported `remote plugin bundle did not contain a standard plugin root with plugin.json`.
The ChatGPT connection worked separately. The direct MCP fallback and its
local credentials were removed after testing.

- After a Codex or marketplace update, retry
  `codex plugin add app-69bc11db874881918718abaca20b68ce@openai-curated-remote`.
- In a fresh Codex session, verify that the official plugin can retrieve an
  account summary and that ChatGPT still has access. Use read-only checks.
  Drop this entry once both work without a separate MCP configuration.
