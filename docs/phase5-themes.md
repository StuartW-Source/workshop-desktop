# Phase 5 — Theme presets and switcher (2026-11-27)

## Pieces
| Piece | What it does |
|---|---|
| `presets/themes/{garage,neon,blueprint}.json` | One file per theme: colours, icons, cursor, fonts, Klassy, blur strength, bar islands, widget palette and style, Kando colours, wallpaper folder |
| `workshop-theme` (CLI) | `garage\|neon\|blueprint\|stock\|list\|current\|build\|snapshot` |
| `org.workshop.themeswitcher` (bar) | Three lamps (current one lit) and a restore-stock button that needs a second click within 4 s |
| `scripts/workshop-fade.qml` | Cross-fade: a screenshot laid over every screen, faded out once the theme has applied |
| konsave profiles | `stock`, `workshop-garage`, `workshop-neon`, `workshop-blueprint` |

## What a switch changes (all live, no logout)
Colour scheme (generated from Breeze Dark), Plasma style, icons, cursor, fonts (refreshed over
D-Bus), Klassy window decoration preset, Better Blur DX strength, Panel Colorizer islands
(preset + per-widget overrides), widget palette and style, Kando dial colours, Konsole default
profile, and the wallpaper if the theme's folder has images. Already-open apps pick up fonts and
icons when restarted.

## Telling widgets to reload
Widgets poll `palette.json` (60 s) and the theme switcher polls `~/.config/workshop/theme`
(60 s). For an instant update, `workshop-theme` and `workshop-palette` bump a `workshopStamp`
config key on every `org.workshop.*` widget through Plasma scripting. Each widget declares it in
`contents/config/main.xml` and reloads when it changes. Widgets update within about 1 s.

Rejected: letting widgets read files in-process with XMLHttpRequest. That needs
`QML_XHR_ALLOW_FILE_READ=1` for the whole session, which loosens a Qt default for every QML app.

## Timings (measured)
Theme to theme: about 3.6 s end to end, including the fade (it was 20–25 s before the
Phase 6 needle fix, while a busy plasmashell answered D-Bus slowly). Stock: about 7 s plus a
plasmashell restart. Stock back to a theme: about 20 s, including rebuilding the bar.

## Known limits
- (Fixed in Phase 6: the fade is now a layer-shell overlay, above the panels.)
- The theme wallpaper folders are empty, so switching keeps the current wallpaper for now.
- Some settings restored by `stock` (window decorations, KWin effects) are only fully back after
  logging out and in.

## Bugs fixed in this phase (incl. Phase 4 audit)
- Widgets and the switcher lagged up to 60 s / 15 s behind a theme change (polling only). Fixed
  with the `workshopStamp` push above. Wallpaper palette pushes use it too.
- Gear clock: a property and a function were both called `outline`, which broke gear drawing
  (function renamed `toothPath`).
- Character outline disappeared in Blueprint (outline drawn in the face colour).

> Update: Garage and Neon Tokyo were later replaced by Graphite and Mist; see `docs/themes-minimal.md`.
