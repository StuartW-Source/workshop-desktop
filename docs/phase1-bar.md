# Phase 1 — The bar (2026-11-26)

- Two panels per screen (Plasma screen 0 = DP-1, screen 1 = DP-2): top bar, 40 px, floating;
  bottom dock, 52 px, auto-hide, fit width, task manager shows only its own screen's tasks.
- Top bar islands: [launcher, pager, window title] · [clock] [now playing + Kurve] ·
  [5 system monitors] [volume, network] [tray].
- Volume and network moved out of the tray. Gotcha: the tray creates its default child
  applets as soon as it is added, so `workshop-bar.py` stops plasmashell and deletes those
  child groups from the config. They must stay in `knownItems`, or the tray treats them as new
  and re-enables them.
- Panel Colorizer presets are copied (not symlinked) into ~/.config/panel-colorizer/presets,
  because its preset list uses `find -type d`, which skips symlinks.
- Colorizer exposes D-Bus per instance, e.g.
  `qdbus6 luisbocanegra.panel.colorizer.c167.w168 /preset preset "<preset dir>"`
  (useful for the theme switcher in Phase 5).
- Only 1 virtual desktop exists, so the pager is empty. The gear switcher (Phase 3) needs 6
  desktops for N-1-2-3-4-5.
