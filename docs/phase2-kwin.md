# Phase 2 — KWin and window look (2026-11-27)

| Piece | How | Script |
|---|---|---|
| Blur | Better Blur DX (`better_blur_dx`) replaces stock blur; force-blur class `plasmashell`, docks and menus allowed. Strength 13, noise 6, saturation 175. | `workshop-kwin.sh` |
| Bar blur | See phase1-bar.md: islands must not request blur, or the gaps aren't blurred. | `workshop-colorizer-presets.py` |
| Desktop cube | Built-in `cube` effect, **Meta+Shift+C** (Meta+C was already your "close window"). | `workshop-kwin.sh`, `workshop-shortcuts.py` |
| Wobbly windows | Off by default, toggled with **Meta+Shift+W** (a hidden .desktop command calling `toggleEffect`). Stiffness 20, drag 85, move factor 5. | `workshop-kwin.sh`, `workshop-shortcuts.py` |
| Decorations | Klassy, preset "Workshop" generated from the stock Klassy preset: 12 px corners (same as islands), no side borders, small round buttons, no title separator. | `workshop-klassy.py` |
| Pie menu | Kando 3.0.1, theme `workshop-dial` (`presets/kando/`), menu "Workshop" on **Meta+Space**, autostarts. | `workshop-kando.py` |

Notes
- Better Blur DX key names come from `src/blur.kcfg` upstream. Its README lists Plasma 6.5–6.7
  as supported. It works on 6.8.3, but it's built against the exact KWin version, so after a
  Plasma update rebuild it with `paru -S kwin-effects-better-blur-dx --rebuild`.
- Shortcuts are set live through kglobalaccel D-Bus (`setForeignShortcutKeys`); no logout needed.
- On KDE Wayland Kando only registers a shortcut ID (`workshop-menu`); KDE stores the key.
- `kando` is a wrapper around Electron. Match the process with `^/usr/lib/electron[0-9]*/electron .*kando`
  (an unanchored `pkill -f` can kill the calling shell).
- The Kando menu is rebuilt from Kando's example menu (backed up as `~/.config/kando/menus.example.json`):
  Apps (browser, Dolphin, Ghostty, Settings, System Monitor), Screenshot (Spectacle region/window/
  monitor/all), Next/Previous Desktop and Windows call KWin actions directly. Clipboard, Audio and Bookmarks are kept.
- Klassy only decorates apps that use server-side decorations. Apps that draw their own title bars
  (Claude, many Electron apps) are unaffected.
