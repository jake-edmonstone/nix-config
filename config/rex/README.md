# Rex

## Apply

After `nh darwin switch`, run `rex config check` and `rex config reload`,
then reload Hammerspoon 2. Restart Neovim to pick up its packaged config.
Appearance changes may require quitting and reopening the Rex app.
**Leave the server running** to keep programs alive.

[The Rex module](../../modules/rex.nix) links the bundled CLI and manages
preferences, Lua and theme files. Finish these steps in Settings:

- Import Dracula (dark) and Catppuccin Latte (light) from
  `~/.config/rex/themes/`. Select the matching appearance and reimport
  after palette changes. Rex keeps its own copies.
- Under Terminal, set Option to send Alt and blink speed to Normal.
  Let applications control the cursor shape.
- Set Quick Terminal to This Mac and enable closing on focus loss.

## Navigation

Hyper-T focuses Rex. Hyper-N tiles Rex and Helium 60/40. Cmd-L switches to
the last different session in pane-focus history. Other terminal shortcuts
use [Rex defaults](https://www.superlogical.com/rex/docs/reference/mac-actions).

## Tracker

Hyper-W toggles the dashboard in Quick Terminal over any app. While tracking,
click the menu bar timer to open a specific period.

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
- Press `?` for all shortcuts. The footer shows keyboard hints only.
- The dashboard refreshes on focus. Press `r` for external edits while focused,
  or `q` or Escape to hide without stopping the timer.

Use the dashboard or `tracker start NAME`, `tracker stop [ID]`, `tracker current`,
`tracker export`. Output is JSON; timestamps are Unix seconds.
Log missed work with `tracker add "Study" 09:00 10:30` (today, local time)
or `tracker add "Study" "2026-12-30 09:00" 10:30`. The end defaults to the
start date. Specify both dates for overnight work. Overlapping, future and
ambiguous or nonexistent local times are rejected. Running timers are unchanged.
Use `tracker --export start NAME` or `tracker --export stop [ID]` to return
the full history after the operation, including when the timer didn't change.
Reports credit the entire interval to its local start date; weeks begin Monday.
Back up `~/.local/share/tracker/tracker.sqlite3` while idle.

## Restart and Reboot

Rex restores the layout after a server restart, not running processes.
Panes start fresh shells in their saved directories unless they have a
trusted OSC 7577 resume record. The Neovim bridge restores buffers and
layout, not unsaved text or terminal jobs.

## Assignments

Enable Remote Control for `new-assignment` to select the new session.
Ordinary keyboard navigation doesn't need it.

Rex must already be open. The script requires one connected local Mac client,
or an explicit REX_CLIENT containing a full client ID or unique label from
`rex client ls`. It creates a named session with Neovim in the assignment
directory and explicitly selects that session in the app.

Existing directories and session labels are never overwritten. If launching
or selecting the session fails after generation, files are preserved and the
script prints recovery information. Do not blindly retry session creation.
