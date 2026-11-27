# Phase 1 — The bar (2026-11-26)

- Two panels per screen (Plasma screen 0 = DP-1, screen 1 = DP-2): top bar, 40 px, anchored to the top edge (not floating), islands preset always;
  bottom dock, 52 px, auto-hide, fit width, task manager shows only its own screen's tasks.
- Top bar islands: [launcher, pager, window title] · [clock] [now playing + Kurve] ·
  [5 system monitors] [tray incl. volume and network].
- Volume and network stay in the tray: standalone icon applets grow to the full bar height, so
  they looked bigger than tray icons. Colorizer only styles backgrounds; it can't resize icons.
- Tray gotcha (if a tray item is ever moved out again): the tray creates its default children as
  soon as it is added, and re-enables anything missing from `knownItems` as "new".
- Panel Colorizer presets are copied (not symlinked) into ~/.config/panel-colorizer/presets,
  because its preset list uses `find -type d`, which skips symlinks.
- Colorizer exposes D-Bus per instance, e.g.
  `qdbus6 luisbocanegra.panel.colorizer.c167.w168 /preset preset "<preset dir>"`
  (useful for the theme switcher in Phase 5).
- 6 virtual desktops named N 1 2 3 4 5 (`scripts/workshop-desktops.sh`), ready for the gear switcher.

## Tweaks (2026-11-27)
- Clock shows time only (`showDate=false`, forced by `WIDGET_OVERRIDES` in `workshop-bar.py`).
- Pager replaced by `plasmoids/org.workshop.desktopdots`: dots, with the current desktop drawn as a
  pill; click to switch, scroll to step. It becomes the gear switcher in Phase 3.
- Bar panels set to `opacity = translucent`. Adaptive goes opaque, with no blur, whenever a window
  is maximised.
- Islands preset tints the whole bar (Window colour, 18 %) with `blurBehind` on, and KWin blur is
  now enabled (`scripts/workshop-kwin.sh`).
- **Open issue:** the bar's gaps are tinted but not blurred. Checked so far: the blur effect is loaded
  and active, the result is the same under the Breeze Plasma style, and nudging the panel size to
  refresh Colorizer's mask changes nothing. Measured by comparing edge energy inside the bar and
  below it (equal = no blur). Next step: Better Blur DX in Phase 2, which can force blur by window class.
- Island padding: each island's first/last widget gets a per-widget Colorizer override
  ("Workshop island start/end/solo") that extends its background by `ISLAND_PAD` (10 px). Overrides
  replace a widget's settings rather than merging with them, so `workshop-colorizer-presets.py`
  builds them as full configs from Colorizer's own `globals.js` defaults (needs `node`).
  `workshop-bar.py` ties them to widget ids. The bar has 14 px side padding so the outer islands
  clear the screen edge.
- Lead for the blur issue: on startup Colorizer logs
  `main.qml:434: TypeError: Cannot read property 'cfg' of null`. That's the binding that hands the
  blur mask to the panel (`panelBgItem` is null when it first evaluates).
- Fixed widths so islands don't shift when focus or the track changes: window title
  `lengthKind=1, fixedLength=320` (long titles are shortened with "…"), plasmusic
  `useSongTextFixedWidth=true, songTextFixedWidth=220` (long titles scroll). Kurve was already fixed (200).

## Bar blur — solved in Phase 2 (2026-11-27)
Cause: when any island had `blurBehind` on, Colorizer handed the panel a blur mask covering only
the islands. Better Blur DX treats plasmashell as a "Plasma surface" that sets its own blur
region, so it never forces blur onto the gaps. Fix: island `blurBehind` off and panel
`blurBehind` on, with Better Blur DX replacing stock blur (`scripts/workshop-kwin.sh`). Verified
by screenshot edge energy in a gap: 10.3 unblurred, then 5.7 / 4.8 (only Better Blur DX's noise texture remains).
Screenshots do capture blur: tested with a force-blurred test window.
