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
is open as of 2027-01-01. Stock Nushell 0.117.0 uses Reedline 0.53.0,
which can wait up to 100 ms for input before repainting a completed Git job.
In 30 interactive login trials per build in this repo, the patch moved median
Git visibility from 134 to 52 ms and the first prompt from 25 to 31 ms.
Commands typed during the asynchronous update survived all five trials.

- `packages/nushell.nix` pins the PR's [terminal wake commit](https://github.com/nushell/reedline/commit/7562f8995de3e1a27f00d8e9c9fbbebf53a3ea8e),
  not just its diff. It keeps Nu's SQLite dependency and adapts the edit
  command parser. This requires a local Nushell build.
- The override falls back to stock on any Nushell version change. Check the
  new release's Cargo.lock for a Reedline release containing the fix.
- Before retiring the overlay, run the [Nushell benchmark](bench/README.md#nushell-performance)
  from this repo with both binaries and a compatible config:
  `python bench/nushell.py --binary /path/to/patched/nu --compare /path/to/stock/nu`.
  Compare median and p90 for login and nested shells. Stock should match the
  patched build's prompt responsiveness without the old ~100 ms Git redraw
  delay on either the first or subsequent prompts. Require the input checks
  to pass and verify history search and completions manually.
- Once stock passes, remove the overlay file and its `flake.nix` import.
  Keep Git asynchronous and run `nix build --no-link .#checks.aarch64-darwin.config`.

## Neovim bracket matching

**Status:** [matchparen.nvim](https://github.com/monkoose/matchparen.nvim)
avoided 18 synchronous parses in the Typst typing benchmark while retaining
insert and normal mode highlights. The built-in plugin stalled for about 12 ms.

- Track [Neovim #39855](https://github.com/neovim/neovim/issues/39855).
  Retest typing and bracket highlighting in both modes before removing the plugin.

## Neovim Tree-sitter query analysis cache

**Status:** Local Darwin optimization in `packages/neovim/treesitter-cache`. It relies on
Tree-sitter 0.27.1 private query fields and the Nixvim wrapper layout. It skips
pattern analysis only for matching parser identities and exact query bytes.

Track [analysis performance](https://github.com/tree-sitter/tree-sitter/issues/6112)
and [query caching](https://github.com/tree-sitter/tree-sitter/issues/1942).
The [serialization proposal](https://github.com/tree-sitter/tree-sitter/pull/2594)
was closed. On a version bump, review every field written by
`ts_query__analyze_patterns` before updating the guard. Run the Neovim check
and compare C++ and Typst startup against `nvim-unoptimized` (see bench/README.md).
Remove the module when upstream closes the timing gap or provides a supported cache.

## Neovim scrolling on wrapped lines

**Status:** Keep `scrolloff=4` and the current `j`/`k` mappings. As of 2027-01-01,
[upstream help](https://github.com/neovim/neovim/blob/master/runtime/doc/options.txt#L5641)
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

**Status:** On 2027-01-01, `codex features list` in Codex 0.180.0 still
reported `mcp_2026_07_28` as enabled and under development. The opt-in
triggers a startup warning. The unpatched server's `typst_docs` tool returned
the official [Heading reference](https://typst.app/docs/reference/model/heading/).

- `modules/codex.nix` enables `features.mcp_2026_07_28` and sets
  `CODEX_MCP_PROTOCOL_VERSION=2026-07-28` on the Typst server entry. See the
  [upstream conformance test](https://github.com/openai/codex/blob/rust-v0.173.0/scripts/mcp_conformance/run_codex_compliance.py).
- Once the configured Codex version supports this protocol as stable, test
  discovery and an official docs lookup again. Remove the opt-in settings only
  if no longer required, then drop this entry once Typst works without the
  startup warning. Do not suppress warnings globally.

## Sioyek macOS packaging

**Status:** The PR below remains open as of 2027-01-01. On 2026-12-24,
[nixpkgs master](https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/si/sioyek/package.nix)
still had the same resource-placement bug as the locked package. Stock Sioyek
`2.0.0-unstable-2026-11-04` installs shaders, default configs, and the
tutorial in `Contents/MacOS`, but Sioyek reads them from `Contents/Resources`.
Missing shaders leave PDF pages blank.

Upstream fix: [nixpkgs#566097: install Darwin resources into Contents/Resources](https://github.com/NixOS/nixpkgs/pull/566097).
Once this fix or an equivalent one reaches the locked nixpkgs revision, remove
the `programs.sioyek.package` override in `modules/sioyek.nix`. Verify that the
stock app renders PDFs, launches with Hyper-P, and hides when switching away.

Keep the stock Qt wrapper. With only the resource fix, Hammerspoon saw a
valid PID and hid Sioyek on the first switch in all three trials.

## Snacks image detection in Rex

**Status:** [Snacks #3008](https://github.com/folke/snacks.nvim/issues/3008)
is in the backlog as of 2027-01-01. It covers standalone PNGs, not inline
images. [Rex supports both](https://discord.com/channels/1546797889009881158/1565841234893733959).

- `config/nvim/lua/config/ui.lua` sets `SNACKS_GHOSTTY=true` inside Neovim
  only for Rex. This [override](https://github.com/folke/snacks.nvim/blob/main/docs/image.md)
  enables Unicode placeholders for inline images; `image.force` alone does not.
- Once [terminal detection](https://github.com/folke/snacks.nvim/blob/main/lua/snacks/image/terminal.lua)
  recognizes Rex, remove the override and TODO. Restart Neovim in Rex and
  test a PNG, inline Typst images and `:checkhealth snacks`. The separate
  executable check can fail even when rendering works.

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

Rex restored all 25 panes but attempted no Codex resumes despite six
registrations. Two Neovim records were rejected separately because of
Fish wrapper detection, which no longer applies under Nushell.

- Until verified, try stopping the Rex server manually before macOS updates.
  Recover missing sessions with `codex resume` or `nvim -S <snapshot>` using
  the matching file in `~/.local/state/nvim/osc7577/`.
- After a candidate fix, verify that trusted Codex and Neovim sessions
  reopen in their original panes after a macOS update without manually
  stopping Rex. A server-only restart does not exercise the same shutdown path.

## Local Neovim resume in Rex

**Status:** Native OSC 7577 support is in the
[Neovim backlog](https://github.com/neovim/neovim/issues/42995) as of 2027-01-01.
The [0.14 roadmap](https://neovim.io/news/release-0.13/#whither) is not a release commitment.

The `config/nvim/lua/config/rex_resume.lua` bridge writes private, per-instance
layout snapshots and reports `nvim -S <snapshot>`. `config/rex/init.lua` restricts
the command to the editor's `osc7577` state directory. The snapshots do not store
unsaved text or restart terminal jobs, and are not automatically pruned.

Do not prune by age alone: an idle pane may still reference an old snapshot.
Check that opening a file from `nvim .` via mini.files restores only the file.

Once native support is in the configured Neovim build, verify in an isolated
Rex server that separate panes resume twice with their own layouts and a
deliberate quit does not reopen Neovim. Then remove the local bridge and
replace or remove the Rex rule as required by the native implementation.

## Codex smooth scrolling in Rex

**Status:** As of 2027-01-01, no public Codex implementation plan found.
Keep `alternate_screen = "always"` in [Codex](modules/codex.nix). Smooth
terminal scrollback alone does not cover Codex's fullscreen transcript.

Track the [Rex fullscreen scrolling request](https://discord.com/channels/1546797889009881158/1566075919393886208),
the [Kitty protocol proposal](https://github.com/kovidgoyal/kitty/issues/10936)
and [Codex scrolling issues and PRs](https://github.com/openai/codex/issues?q=%22smooth+scrolling%22).
When both sides support a compatible protocol, test slow trackpad scrolling
in both directions through a long fullscreen Codex transcript. Remove this
entry once text moves smoothly between rows without switching to inline mode.

## Rex cursor blink after paste

On 2026-12-26 (Mac `1.0.3-snapshot.2524`), Cmd-V displayed text immediately
but the cursor lagged behind. This also happened in a new tab and with
`^cat`, with or without the Warp shader. A steady line fixed insert mode
only. Keep `blink_line` and `blink_block` in `modules/nushell.nix`.

Nushell sent the cursor-show sequence within about 3 ms of a synthetic
paste in both vi modes. This measures shell output, not Rex rendering.
Track [blinking during input](https://discord.com/channels/1546797889009881158/1565470853913649293);
the reported multi-client trigger isn't confirmed here. Related fixes:
[typing](https://discord.com/channels/1546797889009881158/1548045222750064760)
and [custom keybindings](https://discord.com/channels/1546797889009881158/1555294338752450644).

After a Mac client update, paste a single line while the cursor is in
the invisible phase of its blink cycle. Retire when the cursor appears
immediately at its new position in both vi modes and resumes blinking
when idle.

## Rex Quick Terminal visibility

Two issues have independent removal criteria:

1. **Dismissal race.** Refocusing Safari does not reliably dismiss the panel.
   `config/hammerspoon/dashboard.js` delays dismissal by 100 ms and cancels
   it on newer requests. Auto-hide after sampling visibility can still invert
   a toggle. When `rex -C CLIENT actions` offers absolute show/hide, use those
   for reports and dismissal, remove the timer and test focus loss during
   dispatch. Keep Hyper-W as a toggle.
2. **Workspace visibility.** Press Hyper-G, close GitHub's window, then press
   Hyper-W. With normal app hiding, Rex appears behind Quick Terminal.
   `config/hammerspoon/init.js` parks a single Rex workspace in the bottom-left
   corner on one display. Hyper-T and Hyper-N restore it; Cmd-Tab alone may not.
   Multiple displays or workspaces fall back to app hiding.

Track [Quick Terminal actions](https://www.superlogical.com/rex/docs/reference/mac-actions#action-client-quick-terminal-toggle)
and [Ghostty #8414](https://github.com/ghostty-org/ghostty/issues/8414).
When Rex can show just the panel while hidden, test normal hiding without
explicit unhide over Safari and in the GitHub case. Verify dismissal keeps
Rex hidden and Hyper-T/N restore layouts. Remove the parking helpers,
call sites, tests and docs.

## Rex standalone floating blocks

**Status:** Hyper-W uses [Quick Terminal](https://www.superlogical.com/rex/docs/reference/mac-settings#quick-terminal-window)
as a dedicated Tracker panel. A floating layer inside a tab cannot appear
over other apps on its own. Detaching a tab previously moved the wrong tab.

- Check the [Mac actions](https://www.superlogical.com/rex/docs/reference/mac-actions)
  and [Lua API](https://www.superlogical.com/rex/docs/reference/api) for a way
  to toggle a standalone block over any app without taking over Quick Terminal.
- If supported, replace the named session, first-launch error matching and
  Mac client lookup in `config/hammerspoon/dashboard.js` and
  `config/rex/{dashboard,quick_terminal}.lua`. Retest whether the explicit
  unhide is still needed to keep the main Rex window behind the current app.
- Retire after verifying Hyper-W and menu reports reuse one panel from Rex
  and Safari, no tabs move, and q, Escape and focus loss dismiss the panel
  without stopping the timer.

## Rex Lua block API review

**Ongoing:** At each tech debt review and Rex Server upgrade, check the
latest [changelog](https://www.superlogical.com/rex/changelog) and [API reference](https://www.superlogical.com/rex/docs/reference/api)
for breaking changes, deprecations and new helpers. Last tested:
`1.1.0-preview.5` on 2027-01-01 with an isolated server and temporary database.

- `config/rex/tracker.lua` uses method keys, `checked` for the selected
  report, `?` help and `frame:hints()`. Test narrow widths and remapped keys.
- Holding j/k or Up/Down moves only once. In isolated tests, raw `key(self, ev)`
  received `ev.held=true` on repeats, but method keys fired only on press.
  Recheck native repeat support before adding custom dispatch. Verify held
  navigation repeats without repeating start, stop or new task actions.
- `self:input` works in-pane for task creation, literal `2x` and Escape.
  Pasted lines join without spaces; external report calls can block for
  over five seconds. Test the Mac dialog separately.
- Keep both `rex.exec` error checks: nonzero exits return `ok = false`,
  missing executables return `nil, err`. Protect export parsing with `pcall`.
- Review `config/rex/{dashboard,quick_terminal,tracker,time_data}.lua` for
  simpler native helpers. Revisit `frame:list` when it supports clipped names
  with right-aligned durations. Profile with `rex.profile.callbacks()`.
- Run `nix build --no-link .#checks.aarch64-darwin.tracker`. On an isolated Rex
  server with a temporary Tracker database, verify opening, creating,
  switching and stopping tasks, refreshing reports, resizing and closing.
- Record the version, date and findings here. Keep this entry while we
  maintain a custom block, even when no changes are needed.

## Rex last-used session shortcut

**Status:** As of 2026-12-24, the macOS request remains active. Cmd-L still
uses Lua because Rex lacks a native equivalent of tmux's `switch-client -l`.

- [Last used session](https://discord.com/channels/1546797889009881158/1575442023828426884)
  tracks native support and includes the community workaround: look up a
  different session with `focus_history.reverse` and select it in the client.
- Check Mac client actions after upgrades. The completed
  [Windows request](https://discord.com/channels/1546797889009881158/1582795940710981696)
  does not confirm Mac support. `last_session` is our custom action.
- This uses server-side pane focus, not the client's session-view history.
  It can miss a session that was viewed without focusing a pane and does not
  track switches between servers. `session.previous` follows sidebar order.
- Once Rex has a native last-used-session action, bind it in `config/rex/init.lua`
  and remove the custom action and its `TODO`. Verify that repeat presses toggle
  between the last two sessions, including after switching via the sidebar.
