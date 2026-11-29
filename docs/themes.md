# Graphite and Mist (2026-11-27)

Garage and Neon Tokyo were replaced by two monochrome themes in a sleek, minimal, rounded style
that matches the launcher. Blueprint is unchanged. The old definitions are in
git history (removed in the audit).

## Look
- **Bar:** pills. No frosted band (`islands.panelBlur: false`, panel alpha 0): the islands sit
  directly on the wallpaper, radius 16 on a 40 px bar, faint hairline edge, soft shadow.
- **Windows:** Klassy with 18 px corners, small round buttons, no separator, title bar in the
  theme's header colour. `workshop-theme` now also selects Klassy as the decoration every time,
  because restoring `stock` puts Breeze back.
- **Gauges:** new `minimal` widget style: flat faces with a hairline rim, no bezel, glow,
  counterweight or carbon, upright numerals, a solid hub. LED strips, lamps and odometer drums use
  soft tinted wells. The gear clock is flat greys tinted from face to ink.
- **Launcher:** follows the theme; light themes get a light card with a lighter shadow.
- **Icons:** Tela-circle grey (round). **Fonts:** IBM Plex Sans, JetBrains Mono.
- Second needles stay colour-coded: Graphite white/soft blue, Mist charcoal/blue.

| | Graphite | Mist |
|---|---|---|
| Window / view | #141518 / #0f1012 | #eceef1 / #f6f7f9 |
| Text | #e6e7ea | #1d1f23 |
| Accent | light grey #d4d7dd | charcoal #2b2e34 |
| Pills | #0e0f11 at 94 % | #f6f7f9 at 94 % |

## Theme schema additions
`islands.panelBlur` (default true) and `islands.vMargin` (default 4); widget `style: "minimal"`.

## Wallpapers
`~/Pictures/Wallpapers/graphite` and `.../mist` are created empty; until they have images a
switch keeps the current wallpaper.

## Midnight, Crimson, Forest
Dark colour variants in the same style, generated from Graphite with their own window, pill,
face and accent colours, Tela-circle icons in the matching colour, and a contrasting second
needle:

| | Midnight | Crimson | Forest |
|---|---|---|---|
| Window / view | #0f1522 / #0b111c | #1a1113 / #140d0f | #101814 / #0b120e |
| Accent | #7aa2f7 periwinkle | #e0566b rose red | #5fbf8a jade |
| Second needle | #f5a97f peach | #ff8a9a rose | #7ee0a8 mint |
| Icons | Tela-circle-blue-dark | Tela-circle-red-dark | Tela-circle-green-dark |

The old `workshop-garage` and `workshop-neon` konsave profiles were removed.

## Rounded popups, Mist split, redder Crimson (later the same day)
- **Popups:** `scripts/workshop-plasma-style.py` generates a small Plasma style per theme
  (`workshop-<name>`, theme JSON `"plasmaStyle": "workshop"`): rounded popup and tooltip frames
  (radius 16 / 12, faint hairline, soft shadow, blur mask that follows the corners) drawn in the
  `ColorScheme-*` colours, so they match the theme. Everything else falls back to Breeze.
  Blueprint keeps the stock style.
- Popups now float just below the bar (all four corners rounded): Panel Colorizer's floating
  dialogs need `floatingDialogsAllowOverride` on Plasma 6.4+, now set in the presets.
- **Mist:** apps are dark (`colors`), while the bar and its popups are light
  (`plasmaColors`, shipped as the Plasma style's own `colors` file).
- **Crimson:** deeper red (window #22090d, accent #ef3e55).

## Desktop: glance card
The instrument cluster didn't suit the minimalist themes, so each theme now picks a desktop
layout (`"desktop"` in its JSON): Graphite, Mist, Midnight, Crimson and Forest use
`org.workshop.glance`, one rounded card with a large clock, the date, and thin ring meters for
CPU, GPU (second-needle colour), RAM and CPU temperature (amber from 80 °C, red from 90 °C).
Blueprint keeps the full dashboard. `workshop-theme` swaps the layout only when it changes
(`~/.config/workshop/desktop-layout`); `workshop-desktop-widgets.py --layout glance|dashboard`
does it by hand.

## XP (2026-11-28)
A deliberately different, nostalgic theme. New theme-file options it uses (all optional):
- `decoration`: `{library, theme, build, borderSize}`: a non-Klassy window decoration (here
  Aurorae `__aurorae__svg__WorkshopXP`, built by `workshop-xp-decoration.py` on the first switch)
  and its border size (`Normal`: XP's frame; other themes `NoSides`).
- `titleFont`: `{family, size, bold}` for window titles.
- `switcher`: the Alt+Tab switcher (default `org.workshop.switcher`; XP `org.workshop.switcher.xp`).
- `splash`: the login splash (default `org.workshop.splash`; XP `org.workshop.splash.xp`).
- `terminal`: `{bg, fg, accent}` for Konsole / Ghostty (XP: black console, grey text).
- `islands.panelBg`: a solid strip behind the islands (XP's blue taskbar).
- `wallpaperBuild`: a script that paints the theme's wallpaper if its folder has none.
- Light colour schemes (window colour brighter than mid-grey) now start from Breeze Light
  instead of Breeze Dark, so all the derived shades suit a light theme.
Aurorae: KWin's SVG decoration engine. The decoration SVG holds four nine-piece frames
(`decoration`, `decoration-inactive`, `decoration-maximized`, `…-maximized-inactive`); each
button SVG holds `active / hover / pressed / inactive / …-center` states. Checked live on Dolphin
(normal and maximised), and that switching back restores Klassy, no side borders and 18 px.

### XP, complete (2026-11-28)
- `"layout": "xp"`: `workshop-bar.py --layout xp` builds one bottom taskbar per screen
  (`XP_LAYOUT`: Colorizer, `org.workshop.xpstart`, the task manager with labels, system tray,
  Pit Board, clock) and no dock. Before replacing the Workshop bar it copies the panel config
  to `~/.config/workshop/bar-snapshot.appletsrc`; going back reads widget settings from that
  copy, so gauges, visualizer and tray choices return as they were. The current layout is in
  `~/.config/workshop/bar-layout`; a theme switch rebuilds only when it changes (about 10 s,
  under the fade).
- Taskbar look: Panel Colorizer draws the bar as a vertical gradient (`sourceType` 5) and the
  notification area (tray, Pit Board, clock) with a lighter gradient through per-widget
  overrides ("XP tray start" adds the darker left edge). The Plasma style gets XP window
  buttons (`widgets/tasks.svg`: glossy blue normal / hover, pressed-in focus, orange attention)
  and a flat, margin-free panel background (the Workshop one is the dock's padded pill).
- `org.workshop.xpstart`: the start button, sized from the bar (3.2 × its height); shown as its
  full representation (a compact representation with size hints never showed in the panel).
- Start menu and turn-off dialog: `scripts/workshop-launcher-xp.qml`,
  `scripts/workshop-power-xp.qml`, loaded by the resident launcher next to the Workshop ones;
  each window checks `launcherStyle()` (the current theme) and the other steps aside. New
  backend slots: `launcherStyle`, `userInfo` (name from the account, picture from `~/.face.icon`
  or AccountsService), `pinnedApps` (default browser; a real mail app if there is one, else
  Files), `logOff` (KDE's log-out prompt), `askPower`, `homeDir`; `doPower("suspend")` for
  Stand By.
- `"desktop": "none"`: no desktop card. `"fontFiles"`: Wine's own Tahoma is linked into
  `~/.local/share/fonts` (no package installed).
- Tested: start menu (pins, most used, All Programs → Office cascade, search for "kate"),
  turn-off dialog (cancelled), Crimson → XP → Crimson → XP round trip with both screens.

### XP, matched to a reference screenshot (2026-11-28)
- Taskbar 30 px. Window buttons from **every screen** (`showOnlyCurrentScreen` false), fixed
  narrow width, one line, left-aligned (`fill` false, a spacer pushes the tray right), no pinned
  launchers, grouped only when full. Start button 3.35 × the bar height.
- Notification area: `org.workshop.xpclock` shows "4:24 PM" in Tahoma (Plasma's clock can only
  write "04:24 PM" in a 24-hour locale); hover for the date, click for date/time settings.
  Tray widgets use full-colour icons in XP (palette `"trayIcons": "colour"`). Two traps found:
  Plasma serves the line ("symbolic") version of any icon shown by name in a panel, so the Pit
  Board draws its colour mouse from the SVG file; and Colorizer's foreground colour recolours
  icons, so it's off for the XP taskbar (text is already white from the Plasma style). The Pit
  Board's width is rounded to whole pixels (a fractional width left a 1 px seam).
- Start menu re-proportioned from the reference: 420 px wide, two equal columns, 60 px header,
  38 px footer, 12 px Tahoma. Right column: My Documents, My Recent Documents ▶ (recent files
  submenu), My Pictures, My Music, My Computer, Control Panel, Help and Support (KDE UserBase),
  Search, Run. Its icons render at 32 px and scale down, since smaller sizes come back as line
  icons. Printers and Faxes is left out (no printer settings module installed).
- Plasma's own volume icon stays a line glyph in the panel (not something a theme can change).

### Fix: black desktop after switching away from XP from a widget (2026-11-28)
Switching between XP and a Workshop theme rebuilds the bar, which restarts plasmashell. From a
terminal that worked; from the theme switcher it didn't: widgets run commands through Plasma's
executable engine, so the switch ran inside plasmashell's systemd unit, and stopping plasmashell
killed it half way, before it started the shell again. Now `workshop-theme` (theme switches,
`auto on`) and `workshop-bar.py` check `/proc/self/cgroup` and, inside plasmashell, re-run
themselves as a transient user unit (`systemd-run --user --collect`) and exit
(`workshop-common.detach_from_plasmashell`). Tested by clicking XP and then Crimson in the
switcher.
Also: widgets inside the system tray never received the refresh stamp (Plasma's scripting
can't reach tray children), so the switcher showed the old theme and its icons kept the old
style. They now run `workshop-wait-change` (inotify, no polling) on the theme file, which
workshop-theme writes last, and reload when it returns. Clicking the current theme re-applies
it instead of doing nothing. Tray popups are sized for the theme switcher (480 × 560) now that
the Pit Board has its own popup.

## Lightning and Amethyst (2026-11-28)
Both built from the wallpapers in their folders: each image was reduced to its ten main
colours (Pillow median-cut), and the theme takes its base, accent and highlights from those.
- **Lightning** (`Lightning-Wallpaper.jpg`): navy #042b50 / #021e3e, steel blue-grey #2b4351,
  amber-gold glow #744c14 up to accent #f0a830, parchment #d3cab8 for text (#ece6d8). Windows
  are the navy itself (no tint needed); gold folders (Tela yellow); embers in amber; the GPU
  needle is steel blue (#6fb4ff) against the amber gauges.
- **Amethyst** (`Amethyst-Wallpaper.jpg`, plus the pastel sunset `Amethyst-Wallpaper-2.jpg`):
  indigo #230b3a, violet #512370, amethyst #a746c3 / #c16fdd (accent #c45ce6), magenta
  #bb2598 / #b90f80 (second accent #b91583, GPU needle #ff5cb8). Windows tinted 6 % toward the
  accent; purple folders (Tela purple); magenta-lilac sparkles (fireflies effect).
- New theme key `defaultWallpaper`: the image a theme starts on before you pick one (Amethyst
  starts on the magenta artwork, which sorts after the sunset).

## Kissa (2026-11-29)
The first theme that leaves the pill look behind while keeping everything Workshop does: an
old coffee house in a terminal. Olive-brown `#1f1c17` and cream `#e8dcc0`, with sage `#a3b07c`
(accent), terracotta `#c97a4a`, slate `#8ea0b8`, mauve `#b08aa3` and gold `#d4a64a`; Iosevka
for everything (`fontFallback`/`monoFallback`: JetBrains Mono until `ttc-iosevka` is
installed); 3 px window corners and square title-bar buttons.

| Piece | How |
|---|---|
| `[ bracketed ]` islands | `islands.sides: {"left": 2, "right": 2}`: Colorizer's custom-side borders on the island's outer ends only (its first widget gets the left edge, its last the right; the ones between none), square, no shadow |
| `CPU:12% 45°` readouts | `widgets.style: "terminal"`: CompactReadout drops the bar, the tag gets a colon and its own colour from `widgets.labels` (CPU sage, RAM terracotta, GPU slate) |
| numbered desktops | the desktop dots show `1 2 3 4`, the current one bold in the accent |
| notification cards | square (3 px) instead of 14 px |
| wallpapers | `workshop-kissa-wallpaper.py` paints two (dusk, night): layered hills in the palette under a low sun or moon, with film grain; no photographs |
| animated wallpaper | warm gold fireflies at 70 % |

### Looks on any theme
`~/.config/workshop/style`: `theme` (default), `classic` or `kissa`. `styled()` in
workshop-theme.py overlays the look on the loaded theme: fonts, Klassy corners and buttons,
`plasmaRadius`, the islands' shape (radius, `sides`, edge colour, shadow, margins) and
`widgets.style`/`labels`. Kissa's readout tags come from the theme's accent, second accent,
second needle, warning and ok colours. XP is never restyled.
