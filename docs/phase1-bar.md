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
