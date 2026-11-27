# Phase 6 — Polish and checks (2026-11-27)

## Idle CPU
Measured from `/proc` over 30 s, nothing playing, one window open.

| | plasmashell | KWin |
|---|---|---|
| Stock desktop | 0.5 % | 1.2 % |
| Workshop (before fix) | 5.1 % | 2.8 % |
| Workshop (after fix) | 1.7 % | 2.0 % |

Percentages are of one core. Each widget alone, in `plasmawindowed`: tachometer 0.7 %, gear
clock 0.5 %, coolant 0.4 %, everything else about 0. The audio visualizer's `cava` sleeps after 5 s
of silence.

**Fix:** CPU readings jitter by a fraction of a percent every second, so the spring-animated
needles (desktop and both bars) almost never settled and kept repainting at 144 Hz. `Dial.qml`
now has a deadband: a needle only moves when the value changes by more than 1 % of the scale,
and the spring stops within 0.25°.

## Theme switching back and forth
18 switches in a row (Garage → Neon → Blueprint, six rounds), with the fade:
- every switch took 3.5–3.7 s, with no failures and no errors in the journal
- no leftover fade overlay or spectacle processes
- the layout stayed intact: 4 panels, 42 panel widgets, 6 desktop widgets on DP-2
- plasmashell memory grew from 572 to 632 MiB (about 3–5 MiB per switch, probably icon and font
  caches for the three icon themes). A plasmashell restart, or the next login, resets it.

Stock → Garage was tested in Phase 5 (the bar and widgets are rebuilt).

## Fade above the bar
The cross-fade windows are now a wlr-layer-shell **overlay** surface (LayerShellQt, started with
`QT_WAYLAND_SHELL_INTEGRATION=layer-shell`), so they cover the panels as well. A test with
an all-red overlay showed red at the bar's pixels on both screens.

## Scaling
DP-2 at 125 % (temporarily, then set back to 100 %): the bar fits with every island visible.
Desktop widgets keep their logical positions and grow with the scale; all of them still fit on
the screen.

## Screenshots
`docs/screenshots/<theme>.jpg` (both screens, half size), `<theme>-widgets.jpg` (desktop widgets
at full size) and `<theme>-bar.png` (left bar).

## Left to tweak (once you can see the desktop)
- The theme wallpaper folders are empty, so a switch keeps the current wallpapers.
- The music island shows as an empty box when nothing is playing.
- Ghostty theme is written but not enabled. Wallpaper Engine support is detection only.
