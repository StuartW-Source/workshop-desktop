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
_Added in later phases._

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
