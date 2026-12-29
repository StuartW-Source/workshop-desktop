# Handoff log (Claude Code <-> Codex)

**Rules.** Whoever pushes adds a new entry at the top of "Log" in the same commit: date, agent, what
changed (files/areas), how it was checked, and anything half-done or risky. Keep entries short. Move
finished "Open items" to the log. Read `AGENTS.md` first for layout, test commands and the owner's rules.

## State
- Branch `main`, pushed to github.com/StuartW-Source/workshop-desktop. Last tests: 150 passing; `workshop-check`: All good.
- Roadmap (`docs/roadmap.md`): all 12 enhancements from 2026-12-12 are built, plus per-screen brightness,
  per-game game mode and wallpaper of the day. Nothing scheduled next.

## Open items
- Check whether the top-right Workshop buttons still open and respond promptly after several hours
  of normal use. The command benchmark passed, but the long desktop session is still unverified.
- OSD popups: the frame image is switched per window width (220-560 px). If a popup is ever wider, add
  that range in `write_pill_frames` (`scripts/workshop-shell.py`) and `OsdItem.pillWidth`.
- The hover rule (select a launcher row only after real mouse movement) is implemented in the launcher,
  XP launcher, clipboard and shortcut sheet; the power menu and snap/veil windows were not changed.

## Log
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
