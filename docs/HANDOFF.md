# Handoff log (Claude Code <-> Codex)

**Rules.** Whoever pushes adds a new entry at the top of "Log" in the same commit: date, agent, what
changed (files/areas), how it was checked, and anything half-done or risky. Keep entries short. Move
finished "Open items" to the log. Read `AGENTS.md` first for layout, test commands and the owner's rules.

## State
- Branch `main`, pushed to github.com/StuartW-Source/workshop-desktop. Last tests: 157 passing; `workshop-check`: All good.
- Roadmap (`docs/roadmap.md`): all 12 enhancements from 2026-12-12 are built, plus per-screen brightness,
  per-game game mode and wallpaper of the day. Nothing scheduled next.

## Open items
- After several hours of use, check both pickers on each monitor. Verify that theme tiles and
  wallpaper thumbnails respond to the first hover and click while the background read finishes.
- After several hours of normal use, open Pit Board and immediately click Workshop settings.
  Confirm the first click still works on both screens. The previous fix alone did not resolve this.
- OSD popups: the frame image is switched per window width (220-560 px). If a popup is ever wider, add
  that range in `write_pill_frames` (`scripts/workshop-shell.py`) and `OsdItem.pillWidth`.
- The hover rule (select a launcher row only after real mouse movement) is implemented in the launcher,
  XP launcher, clipboard and shortcut sheet; the power menu and snap/veil windows were not changed.

## Log
### 2026-12-31, Codex — desktop typing
- A user-local Folder View forwards unhandled printable input via DesktopSearch.qml and D-Bus
  to the resident Workshop launcher. Both launcher styles append early keystrokes. KRunner remains
  available for shortcuts and unmatched searches. Desktop icon type-ahead still takes precedence.
- After Plasma desktop updates, run `python3 scripts/workshop-launcher-setup.py --desktop-only`
  to refresh the local copy. Add `--undo` to restore stock Folder View. Reload Plasma when safe.
- Installed locally. Owner verified typing “dolphin” opened Workshop with the complete word.
  Isolated input test passed, 157 tests passed, workshop-check reported All good. qmllint completed
  with launcher warnings. XP was not tested live.

### 2026-12-31, Codex — theme and wallpaper pickers
- Both pickers cache data through shared/PickerRefresh.qml. Deploy both widgets with the updated
  workshop-theme and workshop-wallpaper scripts for the combined `--picker` reads.
- Forcing `preloadFullRepresentation` on the picker layouts hung Plasma and crashed it on restart.
  Removing it restored both panels. Keep the data cached and let Plasma create the layouts on demand.
- The owner confirmed immediate response on both pickers. Each passed 1,000 offscreen clicks with
  actual changes suppressed. 156 tests passed, workshop-check reported All good, qmllint completed
  with warnings. The final `root.expanded` warning fix was tested offscreen and installed without
  another restart. Long-session verification remains open.

### 2026-12-31, Codex
- New app icons default to the popup. On existing installs run `python3 scripts/workshop-tray.py --install`.
  The user service tracks first-seen IDs in `~/.local/state/workshop/tray-ids.json`. Plasma reads
  comma-separated strings but requires arrays on live writes, including in workshop-bar.py.
  Verified a temporary active icon on both trays. Only theme, wallpaper, Pit Board and the arrow remain.
- Pit Board preloads the main controls, loads secondary pages on demand and keeps unchanged rows
  during refresh. Installed locally. The owner confirmed the first click worked after the restart.
  1,000 offscreen openings passed with simulated updates during clicks. Long-session check remains open.
- 153 tests passed, workshop-check reported All good, qmllint warning count unchanged.

### 2026-12-29, Codex
- Theme switcher, wallpapers, Pit Board and warning lights use shared/CommandRunner.qml. Each call
  gets its own tagged DataSource because disconnecting alone retained keys. Pit Board defers settings
  and theme lists. Both theme pickers keep unchanged buttons.
- Installed locally and restarted Plasma once. 150 tests passed, health check all good, qmllint
  warning counts unchanged. Offscreen, the last 500 of 4,000 echo calls took 252 ms vs 2,179 ms
  before. Two runners received all 100 concurrent results. Long-session check remains open.

### 2026-12-29, Claude Code
- Added `AGENTS.md` and this file so Codex can pick up work.

### 2026-12-21, Claude Code (commits 7238bc7, c1ee96b, a561ed4)
- Launcher/clipboard/keys/XP launcher: a row is selected only when the mouse really moves (`mouseRef` +
  `onPositionChanged`), not when a parked pointer sits under it as the window opens.
- OSD popups (volume, brightness, MouseForge...): pill only. Frame hidden and reshaped as a per-width pill
  (`shell/osd/Osd.qml`, `scripts/workshop-shell.py`), edges off so no rectangular drop shadow, window sized
  exactly to the pill, MultiEffect shadow removed. Checked live with screenshots; 150 tests pass.

### 2026-12 (earlier), Claude Code
- Update guard, busiest-apps cards, Keep awake/Focus, notification centre extras, Meta+/ cheat sheet,
  launcher timer/kill/note, snapshots on the Updates page, scenes, hot corners, sunrise/sunset theme,
  `workshop-doctor`, brightness sliders, per-game game mode, wallpaper of the day; audit and README update.
  See `docs/changelog.md` for the full list.
