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
