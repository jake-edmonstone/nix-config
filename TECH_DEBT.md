# Technical Debt

Temporary workarounds and blocked updates in this configuration. Keep the
corresponding `TODO` comments in the code until each item is resolved.

## Nushell login environment

**Status:** On 2026-12-21, generating the fresh login environment at build
time reduced median time to the first prompt from 39 to 25 ms on this Mac.
[Home Manager's Nushell loader](https://github.com/nix-community/home-manager/blob/master/modules/programs/nushell.nix)
still runs for partially initialized sessions. The fast path relies on its
initialization markers and assumes managed exports are static for this user.

- Recheck when adding session variables that depend on runtime state. The
  config check compares exports against stock Home Manager with a Rex path.
- When upstream provides equivalent native initialization or the speedup
  disappears, remove `modules/nushell-login.nix`, its Darwin import and the
  stock-versus-optimized comparison. Verify fresh and nested shells.

## Nushell asynchronous Git repaint

**Status:** [Reedline #1356](https://github.com/nushell/reedline/pull/1356)
is open as of 2026-12-22. Stock Nushell 0.117.0 uses Reedline 0.53.0,
which can wait up to 100 ms for input before repainting a completed Git job.
In 30 interactive login trials per build in this repo, the patch moved median
Git visibility from 134 to 52 ms and the first prompt from 25 to 31 ms.
Commands typed during the asynchronous update survived all five trials.

- `modules/nushell-overlay.nix` pins the PR's [terminal wake commit](https://github.com/nushell/reedline/commit/7562f8995de3e1a27f00d8e9c9fbbebf53a3ea8e),
  not just its diff. It keeps Nu's SQLite dependency and adapts the edit
  command parser. This requires a local Nushell build.
- The override falls back to stock on any Nushell version change. Check the
  new release's Cargo.lock for a Reedline release containing the fix.
- Before retiring the overlay, run the [Nushell benchmark](tests/README.md#nushell-performance)
  from this repo with both binaries and a compatible config:
  `python tests/bench_nushell.py --binary /path/to/patched/nu --compare /path/to/stock/nu`.
  Compare median and p90 for login and nested shells. Stock should match the
  patched build's prompt responsiveness without the old ~100 ms Git redraw
  delay on either the first or subsequent prompts. Require the input checks
  to pass and verify history search and completions manually.
- Once stock passes, remove the overlay file and its `flake.nix` import.
  Keep Git asynchronous and run `nix build --no-link .#checks.aarch64-darwin.config`.

## Neovim Tree-sitter query analysis cache

**Status:** Local Darwin optimization in `modules/treesitter-cache`. It relies on
Tree-sitter 0.27.1 private query fields and the Nixvim wrapper layout. It skips
pattern analysis only for matching parser identities and exact query bytes.

Track [analysis performance](https://github.com/tree-sitter/tree-sitter/issues/6112)
and [query caching](https://github.com/tree-sitter/tree-sitter/issues/1942).
The [serialization proposal](https://github.com/tree-sitter/tree-sitter/pull/2594)
was closed. On a version bump, review every field written by
`ts_query__analyze_patterns` before updating the guard. Run the Neovim check
and compare C++ and Typst startup against `nvim-unoptimized` (see tests/README.md).
Remove the module when upstream closes the timing gap or provides a supported cache.

## Neovim scrolling on wrapped lines

**Status:** Keep `scrolloff=4` and the current `j`/`k` mappings. As of 2026-12-24,
[upstream help](https://github.com/neovim/neovim/blob/master/runtime/doc/options.txt#L5681)
still notes incomplete `smoothscroll` support for `gj` and `gk`. Holding either
key in wrapped Typst prose can move the viewport several rows at once.
Pre-scrolling with Ctrl-E/Ctrl-Y reduced jumps but changed cursor movement:
on the 80-column PMATH 352 exam practice file, the early-scroll prototype
returned to line 89 instead of 90 after 100 individual `j` presses and 100 `k`s.

When upstream adds support, test native `:setlocal smoothscroll` in Rex at
80 and 132 columns with wrapping and `scrolloff=4`. Repeat the round trip
from line 90, checking for single-row scrolling in both directions, unchanged
cursor positions and normal counted motions (`10j`, `5k`). Enable it in
`config/nvim/lua/config/options.lua` and remove this entry once those pass.

## mini.nvim 0.19.0 in nixpkgs

**Status:** [mini.nvim 0.19.0](https://github.com/nvim-mini/mini.nvim/releases/tag/v0.19.0)
reached nixpkgs master on 2026-12-21 via [PR #605465](https://github.com/NixOS/nixpkgs/pull/605465)
([version bump](https://github.com/NixOS/nixpkgs/commit/077ed7a0733ea98c4293049dd75ef255e3e15d5c)).
As of 2026-12-22, [nixpkgs-unstable](https://github.com/NixOS/nixpkgs/blob/nixpkgs-unstable/pkgs/applications/editors/vim/plugins/generated.nix)
and the locked revision still package `vimPlugins.mini-nvim` at 0.18.0.
The editor temporarily pins 0.19.0 in `modules/neovim-packages.nix`.

- Check `vimPlugins.mini-nvim.version` on upstream `nixpkgs-unstable`, not
  just the lockfile. When unstable reaches 0.19.0
  or newer, flag that it's time to run `nix flake update nixpkgs` and
  replace the entire `mini-nvim.overrideAttrs` expression with plain
  `mini-nvim` so future updates follow nixpkgs again.
- After updating, run `nix build .#nvim` and the [Neovim checks](tests/README.md)
  against the new wrapper. Verify completion, mini.files decorations, both
  bars and wrapped diff overlays (`<leader>go`) on long Typst lines.
- Keep [mini.statuscolumn](https://github.com/nvim-mini/mini.nvim/blob/v0.19.0/doc/mini-statuscolumn.txt)
  enabled when removing the pin. We chose its wrap and virtual-line markers
  after testing Typst and C++ on 2026-12-18. It preserved diagnostic priority
  and gutter width, adding about 0.13 ms per synthetic full redraw.

## Git status in mini.files

**Status:** The [mini.files documentation](https://github.com/nvim-mini/mini.nvim/blob/main/doc/mini-files.txt)
leaves Git status to user-defined extmarks. The [April 2024 discussion](https://www.reddit.com/r/neovim/comments/1c37m7c/)
highlights the performance concerns. A [follow-up discussion](https://www.reddit.com/r/neovim/comments/1cfd5w1/)
mentions a possible `mini.extra` integration, not a release commitment.

- Watch [mini.nvim releases](https://github.com/nvim-mini/mini.nvim/releases) for
  Git decorations in the explorer itself, not just a Git picker.
- Before replacing `config/nvim/lua/util/mini-files/git.lua`, verify staged,
  unstaged and mixed changes, parent directory indicators, and alignment in
  directories with no changes. Check rapid navigation for stale signs or lag
  using `tests/test_mini_files_git.lua` and the navigation benchmark.
- Keep `config/nvim/lua/util/git_status.lua` while the `<leader>gs` picker uses it.

## Typst docs MCP protocol stability

**Status:** On 2026-12-22, installed Codex CLI 0.179.0 and
[upstream main](https://github.com/openai/codex/blob/main/codex-rs/features/src/lib.rs)
still classified `mcp_2026_07_28` as under development. It is off by default.
Enabling it triggers a startup warning. The unpatched server's `typst_docs`
tool returned the official [Heading reference](https://typst.app/docs/reference/model/heading/)
with Codex 0.179.0 on 2026-12-22.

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
is open as of 2026-12-22. It requests standalone PNG support; verify inline
images separately. Upstream still does not recognize Rex.

Snacks' supported-terminal table does not include Rex, so it reports missing
Kitty graphics support and cannot select inline Unicode-placeholder rendering.
Rex supports both capabilities: [maintainer confirmation](https://discord.com/channels/1546797889009881158/1565841234893733959).
A separate [large-image rendering bug](https://discord.com/channels/1546797889009881158/1567145399859544156)
was marked completed on 2026-11-03.

- `config/nvim/lua/config/ui.lua` sets `SNACKS_GHOSTTY=true` only when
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

## Rex tab startup on macOS

**Status:** Keep native Cmd-T. On 2026-12-21, Rex 1.1.0-preview.2 took a
median 97 ms to reach the first prompt via the terminal API. Explicitly
setting Nu and its arguments still used `/usr/bin/login` (100 ms). Setting
`login=false` and launching `nu -il` directly took 65 ms. These timings
include CLI overhead, not the Mac client's rendering time.

- Track [native login bypass](https://discord.com/channels/1546797889009881158/1572421950280704132),
  [slow local splits](https://discord.com/channels/1546797889009881158/1569650453904359465)
  and [restored panes ignoring the startup command](https://discord.com/channels/1546797889009881158/1578014499036729364).
- Recheck when Rex offers a native server setting or optimizes login.
  Compare fresh tabs and splits, then verify working directory, SSH agent,
  file limits and program resume after a server restart before switching.
  Retire this entry if the delay disappears.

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

## Rex program resume after macOS updates

**Status:** Partial restore on 2026-12-21 with Rex Server `1.1.0-preview.1`.
The [upstream reboot report](https://discord.com/channels/1546797889009881158/1584230332910010448)
is active and describes the same symptom with Pi. Rex may discard resume
records if macOS terminates programs before the server saves its state.
That sequence is not confirmed locally.

Rex logged a clean shutdown and restored all 10 sessions and 25 panes. It
relaunched two LazyGit and three Neovim instances, but attempted no Codex
resumes despite six earlier registrations. Two Neovim records were separately
rejected as wrapped by `fish_key_reader` before shutdown. Switching to Nushell
removes that Fish-specific ambiguity for new panes, but does not address
the missing Codex resumes.

- Until verified, try stopping the Rex server manually before macOS updates.
  Recover missing sessions with `codex resume` or `nvim -S <snapshot>` using
  the matching file in `~/.local/state/nvim/osc7577/`.
- After a candidate fix, verify that trusted Codex and Neovim sessions
  reopen in their original panes after a macOS update without manually
  stopping Rex. A server-only restart does not exercise the same shutdown path.

## Local Neovim resume in Rex

**Status:** As of 2026-12-16, native OSC 7577 support is still pending in
[neovim/neovim#42995](https://github.com/neovim/neovim/issues/42995).

The [Neovim 0.13 announcement](https://neovim.io/news/release-0.13/#whither)
lists session redesign and OSC 7577 among the 0.14 topics, not as a release commitment.
The related [terminal-state PR](https://github.com/neovim/neovim/pull/41399)
does not replace the local OSC 7577 bridge.

The `config/nvim/lua/config/rex_resume.lua` bridge writes private, per-instance
layout snapshots and reports `nvim -S <snapshot>`. `config/rex/init.lua` restricts
the command to the editor's `osc7577` state directory. The snapshots do not store
unsaved text or restart terminal jobs, and are not automatically pruned.

Community alternatives: [jeffrom/nvim-osc7577](https://github.com/jeffrom/nvim-osc7577)
and [nimma15/osc7577-nvim](https://github.com/nimma15/osc7577-nvim).
Test `nvim .` followed by opening a file in mini.files before adopting either:
restoring must not reopen the directory. Avoid copying jeffrom's 30-day
pruning rule: an idle pane can still reference an old snapshot. On 2026-12-17,
165 snapshots totaled 239 KiB and none was over 30 days old.

Once native support is in the configured Neovim build, verify in an isolated
Rex server that separate panes resume twice with their own layouts and a
deliberate quit does not reopen Neovim. Then remove the local bridge and
replace or remove the Rex rule as required by the native implementation.

## Rex Timewarrior status integration

**Status:** Tested the native Timewarrior dashboard on an isolated Rex
Server 1.1.0-preview.4 on 2026-12-24. All three reports reused one block.
After activation, verify Hyper-W toggles Quick Terminal from Rex and other
apps without moving tabs, and that Escape, q and focus loss hide it. Check
the Hammerspoon menu timer follows task switches, opens each report and
disappears on stop. If this meets the need, retire this entry without
waiting for Rex widgets.

The former tmux status line displayed the active Timewarrior tag and current
interval duration, refreshed every five seconds. The native Rex
setup has no equivalent persistent status display. Rex's program-status
protocol is not a general-purpose replacement for a configurable status bar.

- Upstream: [UI Modification Hooks](https://discord.com/channels/1546797889009881158/1567573986416656404),
  an active request for custom status text, colors, and Lua-driven UI modules.
- Related: [Widgets?](https://discord.com/channels/1546797889009881158/1565714558062952459),
  a request for persistent custom widgets across tabs and panes. Rex deferred
  it on 2026-10-30 and mentioned future plans without giving a timeline.
- Rex Server `1.1.0-preview.1` (2026-12-18) introduced
  [block plugins](https://www.superlogical.com/rex/docs/reference/api#serverplugin_restart)
  declared with `rex.plugin` in `init.lua`. Server `1.1.0-preview.2` (2026-12-21)
  added experimental support for writing blocks entirely in Lua with
  `rex.block_type` and `rex.tui`. These blocks still render in a pane, not
  in a persistent toolbar shared across tabs.
- Considered [rex-statusline](https://github.com/kenbanks-peng/rex-statusline).
  It runs a background service and Oh My Posh to render a
  [floating overlay per tab](https://github.com/kenbanks-peng/rex-statusline/blob/main/docs/rex-integration.md).
  Its documented shell integrations cover Bash and Zsh, not Nushell.

## Rex Quick Terminal visibility

**Workaround:** With normal app hiding, press Hyper-G, close GitHub's window
with the red button, then press Hyper-W. Rex's main workspace appears behind
Quick Terminal. Explicitly unhiding Rex avoids raising it over another window
but still exposes it on an empty desktop.

- `config/hammerspoon/init.js` parks a single Rex workspace in the bottom-left
  corner on one display. Hyper-T and Hyper-N restore it; Cmd-Tab alone may not.
  Multiple displays or workspaces fall back to app hiding.
- Track [Rex's Quick Terminal action](https://www.superlogical.com/rex/docs/reference/mac-actions#action-client-quick-terminal-toggle).
  The [Rex Dock report](https://discord.com/channels/1546797889009881158/1584823632058777690)
  has a different trigger. [Ghostty #8414](https://github.com/ghostty-org/ghostty/issues/8414)
  describes the same macOS hiding issue.
- When Rex can show only the panel while the app is hidden, test normal
  hiding without the explicit unhide. Repeat the GitHub case and test over
  Safari. Verify dismissal leaves the workspace hidden and Hyper-T and
  Hyper-N still restore their layouts. Then remove `parked`, `parkRex`,
  `recoverRex`, their call sites and the parking-specific tests and docs.

## Rex standalone floating blocks

**Status:** Hyper-W uses [Quick Terminal](https://www.superlogical.com/rex/docs/reference/mac-settings#quick-terminal-window)
as a dedicated Timewarrior panel. A floating layer inside a tab cannot appear
over other apps on its own. Detaching a tab previously moved the wrong tab.

- Check the [Mac actions](https://www.superlogical.com/rex/docs/reference/mac-actions)
  and [Lua API](https://www.superlogical.com/rex/docs/reference/api) for a way
  to toggle a standalone block over any app without taking over Quick Terminal.
- If supported, replace the named session, first-launch error matching and
  Mac client lookup in `config/hammerspoon/init.js` and
  `config/rex/{dashboard,quick_terminal}.lua`. Retest whether the explicit
  unhide is still needed to keep the main Rex window behind the current app.
- Retire after verifying Hyper-W and menu reports reuse one panel from Rex
  and Safari, no tabs move, and q, Escape and focus loss dismiss the panel
  without stopping the timer.

## Rex Lua block API review

**Ongoing:** At each tech debt review and Rex Server upgrade, check the
latest upstream changelog and [API reference](https://www.superlogical.com/rex/docs/reference/api)
for breaking changes, deprecations and new helpers. Last tested:
`1.1.0-preview.4` on 2026-12-24.

- Keep manual key dispatch and the inline task field for now. On preview.4,
  method `keys` intercepted a typed `2` in our `rex.tui.field` and switched
  reports. Tested together, native `keys` and `self:input` worked: `2` switched
  reports outside the prompt, Enter submitted `2x` literally, and Escape
  cancelled. However, `self:input` joined pasted lines without spaces and
  blocked an external report call
  past Hammerspoon's five-second timeout. Retest whether a menu selection
  can cancel a draft immediately and a multiline paste preserves word breaks.
- Estimated savings are only 10–15 lines in the roughly 270-line tracker,
  possibly fewer once mouse support is accounted for. Reconsider migration
  if native methods simplify both keyboard and mouse handling.
- Two runs per variant on an isolated server showed similar report-switch
  medians (30–31 ms including CLI send and capture). No clear speed reason
  to migrate. Drawing improvements apply without config changes.
- `rex.exec` can now yield inside `pcall`, but nonzero exits still return
  `ok = false` and missing executables return `nil, err`. Keep checking both;
  use `pcall` for parsing the export.

- Confirmed `on.paste`, stoppable `self:every` timers, persisted selection,
  and clickable `frame:hints` via `:at(x, y)`. Revisit `frame:list` when it
  can render right-aligned durations alongside clipped task names. Compare
  [Rex Board](https://github.com/fzdwx/rex-board/blob/5553662855df8657b6172f185d3759d85173e818/plugin/rex-board.lua#L81)
  and the [Kaomoji picker](https://github.com/chrismo/agent-rig/blob/b104a55dae34bc5b1bd394a2e1ad8f7619aefb2e/terminal/rex/kaomoji.lua#L104).
  Use `rex.profile.callbacks()` in an isolated copy to check render costs.
- Compare `config/rex/{dashboard,quick_terminal,tracker,time_data}.lua`
  with current block lifecycle, input, rendering, timer and process APIs.
  Prefer native helpers where they simplify the code without changing behavior.
- Run `nix build --no-link .#checks.aarch64-darwin.timewarrior`. On an isolated Rex
  server with a temporary Timewarrior database, verify opening, creating,
  switching and stopping tasks, refreshing reports, resizing and closing.
- Record the version, date and findings here. Keep this entry while we
  maintain a custom block, even when no changes are needed.

## Rex last-used session shortcut

**Status:** As of 2026-12-17, the macOS request remains active. Cmd-L still
uses Lua because Rex lacks a native equivalent of tmux's `switch-client -l`.

- [Last used session](https://discord.com/channels/1546797889009881158/1575442023828426884)
  tracks native support and includes the community workaround: look up a
  different session with `focus_history.reverse` and select it in the client.
- The [Windows request](https://discord.com/channels/1546797889009881158/1582795940710981696)
  was marked completed. On 2026-12-16 a developer announced the toggle for
  the next Windows snapshot. This does not confirm macOS support. Check
  `rex actions` after updates; `last_session` is our custom action.
- This uses server-side pane focus, not the client's session-view history.
  It can miss a session that was viewed without focusing a pane and does not
  track switches between servers. `session.previous` follows sidebar order.
- Once Rex has a native last-used-session action, bind it in `config/rex/init.lua`
  and remove the custom action and its `TODO`. Verify that repeat presses toggle
  between the last two sessions, including after switching via the sidebar.
