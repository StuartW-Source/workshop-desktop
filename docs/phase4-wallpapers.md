# Phase 4 — Wallpaper switcher and palette (2026-11-27)

## Pieces
| Piece | What it does |
|---|---|
| `org.workshop.wallpapers` (bar, tray island) | Popup with one tab per folder and a thumbnail grid (decoded at 320 px, async, cached). Click applies to this screen; "All screens" applies everywhere. Highlights the current wallpapers, shows the derived palette, "Open folder" button |
| `workshop-wallpaper` (CLI) | `set <img> [--screen N\|all] [--no-palette]`, `folders`, `status`. Sets wallpapers per screen through Plasma scripting (`plasma-apply-wallpaperimage` would overwrite every screen) |
| `workshop-palette` (CLI) | Extracts accent / accent2 / bg / fg (median-cut, 12 colours, vividness-ranked) and pushes them |

## Folders
`~/Pictures/Wallpapers/{garage,neon-tokyo,blueprint}/` (created, empty) plus your existing
`~/Pictures/Wallpaper/` (left as it is). Any extra subfolder of `~/Pictures/Wallpapers` becomes a tab.

## Where the palette goes
- Plasma accent colour: `plasma-apply-colorscheme --accent-color` (writes it into the scheme's
  colours; there's no `AccentColor` key to read back).
- Bar: Panel Colorizer island borders use the system highlight, so they follow the accent.
- Widgets: `~/.config/workshop/palette.json` keys accent, needle, led, glow, second. Other keys,
  e.g. `style`, are kept. Widgets re-read it within 60 s.
- Konsole: `~/.local/share/konsole/Workshop.colorscheme` + `Workshop.profile`, set as default.
- Ghostty: `~/.config/ghostty/themes/workshop` is written but not enabled.
- The last palette is saved in `~/.config/workshop/wallpaper-palette.json`.

## Wallpaper Engine
Detected through `kpackagetool6 -t Plasma/Wallpaper -l` (plugin
`com.github.catsout.wallpaperEngineKde`) and the Steam workshop folder for app 431960. Not
installed on this machine, so only detection is built. Applying animated wallpapers needs
the plugin installed to test against.

## Bugs fixed in this phase (incl. Phase 3 audit)
- Plasma's executable engine is shared across the whole plasmashell. Identical command strings
  share one result, which only the first widget to disconnect receives. So palette.json never
  reached most widgets. Every helper call now gets a unique ` #tag` (palette, warning lights,
  character, wallpapers).
- Fuel light / DISK lamp could flash at startup (sensor reads 0 before data); now waits for
  status Ready.
- Two bars ran `checkupdates` at the same moment and fought over its lock, so the UPD lamp could
  drop to 0. Now staggered randomly, and errors keep the previous count.
- Character requested missing sprite files on every mood change (log spam). Now it lists the
  folder first.
- Wallpaper button icon was full bar height; it's now tray-icon size.
