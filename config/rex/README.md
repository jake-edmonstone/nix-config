# Rex

Rex is the primary terminal and session manager. Hyper-T focuses Rex; Hyper-N
places Rex beside Helium in a 60/40 split. Ghostty and tmux are no longer
installed by this configuration.

## Apply

Run `nh darwin switch`, then `rex config check` and `rex config reload`.
Rex does not watch init.lua. Restart Neovim after switching; appearance
preferences may require quitting and reopening the Rex app. Do not stop its
server: that ends running programs.

The official beta installer/updater owns the app and bundled server. Home
Manager links its Current CLI and deploys config and generated theme files.
No additional Rex server is installed.

## Timewarrior

The dashboard uses Rex's experimental Lua block API (tested on Server
1.1.0-preview.4). After switching, run `rex config check` and `rex config reload`,
then reload Hammerspoon 2. Set Rex Quick Terminal to This Mac and enable
closing on focus loss. Hyper-W toggles the same dashboard over any app.
It occupies the Quick Terminal, leaving normal tabs alone. While
tracking, click the macOS menu bar timer to open a specific period.

On one display, switching away with Hyper parks a single Rex workspace at
the bottom-left edge so Quick Terminal can open without revealing it. Use
Hyper-T or Hyper-N to bring it back. If Hammerspoon is unavailable, activate
Rex and choose Window > Center or Fill. With multiple displays or workspace
windows, Hammerspoon uses normal app hiding instead.

- `n`, type or paste a name, Enter: create and start a task. Escape cancels.
- Click, scroll, or use `j`/`k` or arrows to select a task. Double-click or
  press Enter to resume or switch. `s`: stop.
- Click Today, Week or Month or press `1`/`2`/`3`. `h`/`l`: previous or next period.
- Purple bars show each task's share of the selected period's tracked time.
  Below 56 columns, task rows show only names and durations.
- Click any footer action to run it.
- The dashboard refreshes on focus. Press `r` for external edits while focused,
  or `q` or Escape to hide without stopping the timer.

The dashboard groups Timewarrior intervals by tags. New names use a
`task:` prefix so names like “today” aren't interpreted as dates. Starting
these tasks does not copy notes. Legacy tags use `timew continue`, which
also copies the previous interval's annotation. Reports
credit the entire interval to its local start date; weeks begin Monday.

## Appearance

Import `~/.config/rex/themes/Dracula` and
`~/.config/rex/themes/Catppuccin Latte` in Settings > Themes. Select them for
dark and light mode respectively. The palette files follow theme.nix; reimport
after changing their colors. Importing creates app-owned custom themes, so it
is deliberately not repeated automatically on every activation.

Appearance defaults currently cover the UI-selected blendTheme material,
compact panes, pane headers on hover, Maple Mono NF at 18pt, 10% additional cell height,
application-controlled cursor shape and the experimental Warp trail.
The toolbar is always visible above the panes, with Back and Forward arrows
enabled and the Activity and Command Palette buttons hidden. The terminal grid
is anchored to the top with 4pt of vertical padding, tuned for the maximized
laptop window. Terminal padding can match program colors.
They also preserve copy-on-selection, rounded selections, smooth scrolling,
pane glass disabled, inactive-pane fading (`both`), standard inactive-window
pane styles, themed shell icons, up to three tab icons without tinting, tabs
filling available space, and processes shown in Activity. The experimental
quick switcher and agent session naming are disabled. Naming changes apply to
new agent sessions, not existing ones.
Check these in Settings after switching. The trail is not the custom Ghostty
GLSL shader. Disable it in modules/rex.nix if it feels slow, especially in Low
Power Mode, or causes sustained idle CPU use.

Set these remaining UI preferences manually (their stored enum values have
not been verified, so Nix does not guess them):

- Terminal > Keyboard: Option sends Alt.
- Terminal > Cursor: Normal blink speed; do not force cursor style.
- Choose the same light/dark appearance as theme.nix.

Advanced appearance sets 35% window transparency and 20% blur. Rex and Ghostty
use different blur scales. The hidden titlebar and Maple Mono's cv01 feature
are not replicated. Truecolor application output is not remapped.

Pane header visibility can vary with layout and floating panes. Compact styling
reduces spacing, but does not remove the outer frame.
See the [pane-header discussion](https://discord.com/channels/1546797889009881158/1565199822636716163).

## Navigation

Use [Rex's native Mac shortcuts](https://www.superlogical.com/rex/docs/reference/mac-actions):

- Cmd-T opens a tab. Cmd-Shift-[ / ] switches tabs. Hold Cmd for number
  hints and press Cmd-1 through Cmd-9 to select a tab.
- Cmd-N creates a session and Cmd-K opens the session picker.
- Cmd-D splits right, Cmd-Shift-D splits down, and Cmd-Shift-Return zooms.
- Cmd-Option-arrow focuses a pane and Cmd-[ / ] cycles through panes.
- Cmd-W closes the focused pane, falling back to the tab or window.
  Confirmation depends on activity. Cmd-Shift-T reopens a closed pane.
- Cmd-Shift-C enters copy mode. Use h/j/k/l to move, v/V/Ctrl-V to select,
  y or Enter to copy and exit, and Esc or q to cancel.
- Use Cmd-Shift-P for New Floating Pane and `rex config reload` to reload Lua.

Cmd-L is the only custom shortcut. It switches to the last different session
in Rex's pane-focus history, not the previous session in sidebar order.
Ctrl-B, Ctrl-P and Ctrl-N pass through to terminal applications.

## Restart and Reboot

Since preview.23, Rex saves sessions, tabs, splits, floating panes, names and
IDs across server restarts. Terminals reopen as fresh shells in their saved
working directories unless they have a trusted OSC 7577 resume record.
Neovim panes use a local bridge to restore buffers and layout, not unsaved
text or terminal jobs. Terminal scrollback is not restored.
Closing the app without stopping its server leaves running programs intact.
No resurrect plugin is needed for basic layout restoration. See the
[preview.23 release notes](https://discord.com/channels/1546797889009881158/1547349572299395172/1565448157691777055).

Remote Control is needed for agent-driven client actions such as theme import,
and for new-assignment to select its new session, not ordinary keyboard
navigation. Keep it enabled when using new-assignment. Existing
Rex agent hooks and their trust remain managed separately.

## Assignments

Run new-assignment with its existing course, assignment and layout arguments.
Rex must already be open. The script requires one connected local Mac client,
or an explicit REX_CLIENT containing a full client ID or unique label from
`rex client ls`. It creates a named session with Neovim in the assignment
directory and explicitly selects that session in the app.

Existing directories and session labels are never overwritten. If launching
or selecting the session fails after generation, files are preserved and the
script prints recovery information. Do not blindly retry session creation.
