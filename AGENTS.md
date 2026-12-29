# AGENTS.md: read this first (Codex, Claude Code, any coding agent)

This repo is the **Workshop desktop**: a custom KDE Plasma 6.8 desktop (Qt 6, QML, Python) on
CachyOS / Wayland, owned by one user and running live on their machine. Two agents (Claude Code and
Codex) work in it. **Before you start, read `docs/HANDOFF.md`**: it says what changed last, what is
half-done, and how to test. **Before you push, add an entry to it** (rules at the top of that file).

## Layout
- `scripts/`: the `workshop-*` tools (Python/bash), QML windows (launcher, clipboard, keys, power,
  snap, veil), KWin scripts (`.js`). `workshop-theme.py` applies themes; `workshop-check.py` is the health check.
- `plasmoids/org.workshop.*`: Plasma widgets; the bar and Pit Board are built from them.
- `shell/`: replacements for Plasma's own UI (lockscreen, logout, osd, splash).
- `presets/`, `wallpapers/`, `kwin/`: theme data and KWin pieces. `docs/`: README assets, changelog, roadmap, themes.
- `tests/test_workshop.py`: unit tests (standard library only).

## Test (run before every commit)
```bash
python3 -m unittest -q tests.test_workshop     # all tests; must pass
python3 scripts/workshop-check.py              # health check; should print "All good."
/usr/lib/qt6/bin/qmllint <file.qml>            # qmllint is not on PATH
```
Tests never touch the running desktop. Many changes can only be checked live (below).

## Applying changes to the live desktop
- Widgets: `scripts/workshop-plasmoids.sh <plasmoid-ids>`, then restart plasmashell:
  `systemctl --user reset-failed plasma-plasmashell; systemctl --user restart plasma-plasmashell`, wait ~20 s.
- Launcher and its QML windows: `python3 scripts/workshop-launcher-setup.py` (restarts the resident
  launcher; wait ~7 s).
- Shell pieces (OSD etc.): `python3 scripts/workshop-shell.py`, then restart plasmashell.
- Test the on-screen popup: `qdbus6 org.kde.plasmashell /osdService org.kde.osdService.showText input-mouse "text"`
  (object path `/org/kde/osdService`).
- Screenshots: `spectacle -b -n -f -o file.png`. The two screens are 2560x1440 side by side.

## Rules (the owner's standing constraints)
- **Commits**: use the repo's configured noreply identity only; never put the owner's personal email in
  commits, docs or any request. Agents end commit messages with their own `Co-Authored-By:` line.
- **Push only when the owner asks.** Don't force-push. Don't commit `docs/screenshots/monochromatic.png`
  (the owner's untracked 4 MB file): use `git add -A; git reset -q docs/screenshots/monochromatic.png`.
- Don't install packages, edit `/etc`, or use sudo without telling the owner first; give them the command.
- Confirm before deleting anything permanently. Stop only processes you started.
- Don't disturb the owner while they game or watch video: no focus-stealing windows, no clicks over a
  fullscreen app, avoid Plasma restarts during file transfers or games.
- XP-style themes must not copy original Microsoft artwork.
- Plasma 6 / Qt 6 only. Keep code readable and commented in the existing plain style; the repo is public.
- Every user-visible change gets a line in `docs/changelog.md` and, if it is a feature, the README.

## Gotchas learned the hard way
- zsh does not word-split unquoted variables: use `bash -c` for loops over words.
- Executable DataSource results are shared per identical command string.
- Plasma OSD: the window frame is a `PlasmaQuick::DialogBackground` (not a FrameSvgItem). `borders = 0`
  removes its drop shadow; per-width `osd-pill-<w>.svg` frames (made by `workshop-shell.py`) give a pill-shaped blur.
- KWin script screen edges need numeric ids (7 top-left, 1 top-right, 5 bottom-left, 3 bottom-right).
