# Technical Debt

Temporary workarounds and blocked updates in this configuration. Keep the
corresponding `TODO` comments in the code until each item is resolved.

## Typst docs MCP protocol stability

**Status:** Rechecked on 2026-12-05 with Codex CLI 0.174.0. The unpatched
server's `typst_docs` tool returned the official
[Heading reference](https://typst.app/docs/reference/model/heading/), but
[the protocol flag is still under development](https://github.com/openai/codex/blob/rust-v0.174.0/codex-rs/features/src/lib.rs#L1850)
and triggers a startup warning.

- `modules/codex.nix` enables `features.mcp_2026_07_28` and sets
  `CODEX_MCP_PROTOCOL_VERSION=2026-07-28` on the Typst server entry. See the
  [upstream conformance test](https://github.com/openai/codex/blob/rust-v0.173.0/scripts/mcp_conformance/run_codex_compliance.py).
- Once the configured Codex version supports this protocol as stable, test
  discovery and an official docs lookup again. Remove the opt-in settings only
  if no longer required, then drop this entry once Typst works without the
  startup warning. Do not suppress warnings globally.

## Sioyek macOS packaging

**Status:** Local workaround verified on macOS 27.0.1 on 2026-10-04; waiting
for nixpkgs packaging fixes.

Checked on 2026-12-03: the locked stock package,
`2.0.0-unstable-2026-11-04`, still installs shaders, default configs, and the
tutorial in `Contents/MacOS`, but Sioyek reads them from `Contents/Resources`.
Missing shaders leave PDF pages blank. The stock package still enables Qt
wrapping.

Upstream fix: [nixpkgs#566097: install Darwin resources into Contents/Resources](https://github.com/NixOS/nixpkgs/pull/566097).
This PR is still open. It addresses the blank pages, but does not change
executable wrapping. Once it lands in the locked nixpkgs revision, remove the
resource-moving step. Retain the unwrapped executable and `qt.conf` workaround
until the PID/hiding issue is also resolved.

The copied app's Qt executable wrapper also leaves AppKit reporting its PID as
`-1`, so Hammerspoon cannot manage it normally. A temporary copy with the native
executable and corrected resources rendered the tutorial and hid correctly
when switching apps with Hyper.

- Temporary code: `programs.sioyek.package`, `qtRuntime`, and `qtConf` in
  `modules/sioyek.nix`.
- Move the resources into their expected directory and use Qt's supported
  [qt.conf](https://doc.qt.io/qt-6/qt-conf.html) for plugin/QML paths instead of
  wrapping the app executable. Hammerspoon needs no special-case workaround.
- Remove the override and Qt configuration helpers when the stock nixpkgs
  package renders PDFs and exposes a valid application PID. Test both opening
  from Finder/Hyper-P and hiding when switching to another app.

## Neovim nightly for watcher-backed autoread and multicursors

**Status:** Waiting for both watcher-backed autoread and native multicursor
support to reach the nixpkgs Neovim package.

Neovim nightly is used so `autoread` notices external edits through file-system
watchers without custom polling autocommands. The configuration also relies on
native multicursors (the `Q` workflow and `nvim.multicursor` namespace used by
the Ctrl-L clearing binding). Both features must be available before leaving
nightly, including when evaluating Neovim 0.13 as a replacement.

As of 2026-12-03, the locked nixpkgs package and unstable package index both
report Neovim 0.12.6. Upstream stable is
[0.12.7](https://github.com/neovim/neovim/releases/tag/v0.12.7); the
[0.13 release is still pending](https://github.com/neovim/neovim/issues/41449).
The 0.12 line does not meet the requirements above.

- Upstream: [neovim/neovim#37971](https://github.com/neovim/neovim/pull/37971)
- Temporary code:
  - `flake.nix`: the `neovim-nightly-overlay` input and Darwin package override.
  - `config/nvim/lua/config/autocmds.lua`: the commented pre-watcher fallback.
  - `config/nvim/lua/config/options.lua`: the `autoread` dependency note.
- Once nixpkgs Neovim contains both features, verify external-edit autoread
  and native multicursor creation/clearing with the existing Neovim tests.
  Then remove the nightly input, output
  argument, and package override; delete the commented fallback and its `TODO`.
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

## Rex scrollback restoration and agent resumption

**Status:** Rechecked on 2026-12-03. Rex's Server 1.0 release notes still say
scrollback is not restored, and Codex does not report an OSC 7577 resume
command. Rex first shipped OSC 7577 program resume in Server
`0.1.0-preview.25` on 2026-11-25, bundled with macOS `0.1.0-preview.35`.

Rex already restores sessions, tabs, splits, names, IDs, and working directories
after a server restart, as shipped in
[preview.23 on 2026-10-29](https://discord.com/channels/1546797889009881158/1547349572299395172/1565448157691777055).
Terminals without a supported, trusted resume command return as fresh shells.
Program resume launches a new process and does not restore terminal scrollback
or recover arbitrary interrupted computation.

- Scrollback: [Restore sessions after a server restart](https://discord.com/channels/1546797889009881158/1565461187422846977)
  explicitly requests saving previous terminal output. Its layout portion has
  shipped; that does not mean scrollback restoration has shipped too.
- Codex resumption: Rex supports the [OSC 7577 Program Resume Protocol](https://www.superlogical.com/rex/docs/build/program-resume)
  and ships a Codex trust rule, but Codex does not yet report a resume command.
  Claude Code already resumes via its Rex hook. See [Rex Session Restore](https://www.superlogical.com/rex/docs/features/session-restore).
  Rex 1.0 also supports detection-based resume rules for programs that don't
  report a command. A generic relaunch such as `codex resume --last` cannot
  guarantee each pane reopens its own conversation, so it does not resolve
  this entry.
- Related: [Layout restore discussion](https://discord.com/channels/1546797889009881158/1565463064038604908)
  includes community proposals for live server upgrades that preserve terminal
  connections and running processes. This is distinct from restoring after a
  reboot; it is not confirmed as implemented in Rex.
- Keep the server running to preserve live work; closing the GUI alone does
  not require restoration. Neovim has a separate local workaround below.
- Revisit Codex release notes for OSC 7577 support and Rex release notes for
  scrollback restoration. Test in
  a disposable session that scrollback survives a server restart and Codex
  resumes the correct saved conversation in its original pane and directory.
  Do not test by stopping the server while unrelated work is running. Resolve
  each missing capability independently; remove this entry when both work.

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

## Rex Back and Forward toggle missing with top tabs

**Status:** Still reproducible on Rex 1.0.1 on 2026-12-03. With the toolbar
layout set to Above, the enabled arrows are visible, but the toggle is absent
from Interface, Customize tabs, and Settings search.

- Workaround: In **Settings > Interface**, switch the toolbar layout to a
  sidebar, enable **Show Back and Forward buttons**, then switch back to
  **Above**. The arrows remain visible in the top toolbar.
- Upstream: [Back and forward buttons are not supported for horizontal?](https://discord.com/channels/1546797889009881158/1574879519154770022)
  is marked deferred. The [settings reference](https://www.superlogical.com/rex/docs/reference/mac-settings#setting-window-show-back-and-forward-buttons)
  describes support in both the tab bar and the sidebar.
- Remove this entry once the toggle can be changed directly with the toolbar
  set to Above and the arrows still work there.

## Rex tab-number hints and toolbar reveal with Ctrl-B

**Status:** Rechecked on 2026-11-17. Prefix-triggered tab-number hints remain
an active feature request; no native prefix-triggered toolbar reveal setting
was found. No local workaround is installed.

Holding Cmd reveals Rex's tab-number hints, but they do not appear while a
tmux-style key sequence is pending. Our Ctrl-B then 1-9 bindings select tabs
through `client.tab.goto`, so it would be useful to see the corresponding
numbers immediately after pressing Ctrl-B.
When the toolbar is set to Show on hover, pressing Ctrl-B should also reveal
it so those numbers and tabs are visible without moving the pointer.

- Upstream: [Consistent tab numbering](https://discord.com/channels/1546797889009881158/1566437212436955156),
  which requests showing the number legend while a key sequence is pending.
- Related: [Extend hold key number hints for windows](https://discord.com/channels/1546797889009881158/1561730133327618088)
  also discusses custom modifiers and prefix-based tab navigation.
- [Show key sequence hints](https://www.superlogical.com/rex/docs/reference/mac-settings#keyboard)
  lists possible next keys in a separate overlay; it is not a substitute for
  numbers on the actual tabs. [Reveal Toolbar](https://www.superlogical.com/rex/docs/reference/mac-actions#action-client-toolbar-reveal)
  (`client.toolbar.reveal`, normally Cmd-Option-T) can reveal an auto-hidden
  toolbar manually. No dedicated upstream request for revealing it on prefix
  was found; the linked numbering requests do not establish that it is planned.
- Check future Rex updates for this behavior. Verify that Ctrl-B reveals
  the toolbar in Show on hover mode and displays tab-number hints matching
  Ctrl-B then 1-9 in the active tab layout. Check that the toolbar hides again
  after completing or cancelling the sequence. Enable native options if
  required, and resolve the two capabilities independently before removing
  this entry.
