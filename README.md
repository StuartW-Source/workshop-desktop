# Workshop desktop

A custom KDE Plasma 6 desktop for CachyOS on Wayland, themed around gauges, gears and anime.
Built in phases; see `docs/` for the notes from each phase.

## Layout
- `plasmoids/` — custom widgets (Plasma 6 QML)
- `presets/` — theme presets (Garage, Neon Tokyo, Blueprint)
- `scripts/` — helper and CLI scripts
- `wallpapers/` — wallpaper config
- `docs/` — notes from each phase
- `backups/` — local config backups (not tracked by git)

## Install
Packages (AUR, via `paru`): `plasma6-applets-panel-colorizer`, `plasma6-applets-kurve-git`,
`plasma6-applets-window-title`, `plasma6-applets-plasmusic-toolbar`, `konsave`.

```bash
scripts/workshop-colorizer-presets.py   # write and install the Panel Colorizer presets
scripts/workshop-bar.py                 # rebuild all panels (backs up first, restarts plasmashell)
```

`workshop-bar.py` deletes every panel and recreates them: a top bar anchored to the top edge
and an auto-hiding dock on each screen. Settings of existing widgets (clock, system monitors,
tray choices, launchers) are carried over. Use `--dry-run` to see the Plasma script without
running it.

`scripts/workshop-desktops.sh` creates 6 virtual desktops named N 1 2 3 4 5.
`scripts/workshop-kwin.sh` applies KWin settings: Better Blur DX, cube, wobbly windows.
`scripts/workshop-shortcuts.py` sets shortcuts: cube Meta+Shift+C, wobbly toggle Meta+Shift+W.
`scripts/workshop-klassy.py` generates and applies the Klassy "Workshop" decoration preset.
`scripts/workshop-kando.py` installs the Kando dial theme and menu (Meta+Space).

Extra packages (AUR): `kwin-effects-better-blur-dx` (rebuild after Plasma updates), `klassy`, `kando-bin`.

Custom widgets are installed with:

```bash
kpackagetool6 -t Plasma/Applet -i plasmoids/<id>   # first time; use -u to update
```

### The bar
Rounded islands made with Panel Colorizer: panel spacers act as island separators. The bar is
always the **Workshop Islands** preset. **Workshop Solid** is kept as a spare, unused for now.
Volume and network live in the tray so all status icons are the same size.

Edit the look in `scripts/workshop-colorizer-presets.py`, then re-run it.

## Wallpapers and palette
Put images in `~/Pictures/Wallpapers/<theme>/` (garage, neon-tokyo, blueprint, or any folder you
add). Click the wallpaper button in the bar, or use the command line:

```bash
workshop-wallpaper set ~/Pictures/Wallpapers/garage/bike.jpg --screen all
```

The palette is derived from the image and pushed to the accent colour, bar, widgets and Konsole.
`scripts/install-cli.sh` links the `workshop-*` commands into `~/.local/bin`.

## Switch themes
_Added in Phase 5 (`workshop-theme garage|neon|blueprint|stock`)._

## Restore the stock desktop
The original desktop is saved as the konsave profile `stock`. An exported copy is in
`backups/stock.knsv`.

```bash
konsave -a stock
systemctl --user restart plasma-plasmashell
```

Some settings (window decorations, KWin effects) only take effect after you log out and back in.

If the konsave profile is missing, import it from the backup first:

```bash
konsave -i ~/workshop-desktop/backups/stock.knsv
```

Raw copies of `plasma-org.kde.plasma.desktop-appletsrc`, `plasmashellrc`, `kdeglobals` and
`kwinrc` from before any change are in `backups/<timestamp>/`. To restore them by hand, copy them
back to `~/.config/` and restart plasmashell.
