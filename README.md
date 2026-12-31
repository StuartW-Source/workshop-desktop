# Workshop desktop

A complete custom desktop for **KDE Plasma 6** on **CachyOS (Wayland)**: a floating pill bar,
custom widgets, a keyboard-first launcher, a quick panel, snap layouts, animated wallpapers and
fourteen switchable themes, all applied live. Plasma's own Alt+Tab switcher, volume popups, lock
and log-out screens and splash screens are restyled to match. Plasma 6 / Qt 6 only.

Every theme across two 2560×1440 screens, with its own wallpapers:

**Graphite**

![Graphite](docs/screenshots/graphite.jpg)

**Mist**

![Mist](docs/screenshots/mist.jpg)

**Midnight**

![Midnight](docs/screenshots/midnight.jpg)

**Crimson**

![Crimson](docs/screenshots/crimson.jpg)

**Forest**

![Forest](docs/screenshots/forest.jpg)

**Lightning**

![Lightning](docs/screenshots/lightning.jpg)

**Amethyst**

![Amethyst](docs/screenshots/amethyst.jpg)

**Solar** — Goku on the left screen, Vegeta on the right (the same pair as Aurora)

![Solar](docs/screenshots/solar.jpg)

**Aurora** — the same Goku and Vegeta pair as Solar, in Aurora's colours

![Aurora](docs/screenshots/aurora.jpg)

**Kissa** — the bracket-and-text look, with its painted dusk hills

![Kissa](docs/screenshots/kissa.jpg)

**Forever** — made from its own wallpaper with the theme maker

![Forever](docs/screenshots/forever.jpg)

**Monochromatic** — made from its wallpaper with the theme maker

![Monochromatic](docs/screenshots/monochromatic-theme.jpg)

**Portal** — one picture spanned across both screens

![Portal](docs/screenshots/portal.jpg)

**XP** — with Workshop's own painted hills

![XP](docs/screenshots/xp.jpg)

## A tour

Everything below is Workshop's own, drawn in the current theme's colours (shown in Crimson here); a theme switch restyles all of it.

### Launcher

`Meta` (or `Alt+F1`): apps, files, settings, a calculator, unit and currency conversion, emoji (`:`), web search (`?`) and system actions, in one box. Categories along the top; the folders view opens on your recent files.

| Convert units | Find an app | Calculate |
|---|---|---|
| ![Launcher converting 12 km to miles](docs/screenshots/launcher-convert.jpg) | ![Launcher finding Konsole](docs/screenshots/launcher-apps.jpg) | ![Launcher calculating 2^10*3](docs/screenshots/launcher-calc.jpg) |

### Quick menu

The toggle button on the bar (with the mouse's battery beside it). Do Not Disturb, night light, mic, output, game mode, the battery of every device that reports one, your latest notifications, most used apps, shortcuts and power, with a Settings page for the look, bar blur, the animated wallpaper and more.

| Quick menu | Workshop settings |
|---|---|
| ![Quick menu](docs/screenshots/quick-menu.jpg) | ![Workshop settings](docs/screenshots/quick-settings.jpg) |

### The system lamps (the island's first button)

Lit only when something needs you (temperature, disk space, pending updates, failed services); otherwise one dim lamp keeps the card a click away. Updates and storage open pages with the actual packages and clean-ups; each clean-up runs in a terminal so anything that needs your password asks there.

| The lamps | Storage | Updates |
|---|---|---|
| ![System lamps card](docs/screenshots/system-card.jpg) | ![Storage page](docs/screenshots/storage-card.jpg) | ![Updates page](docs/screenshots/updates-card.jpg) |

### Switchers

Theme switcher (any theme, in the Classic or the Kissa look) and the wallpaper switcher (this screen, all screens, or one picture spanned across both).

| Themes and looks | Wallpapers |
|---|---|
| ![Theme switcher](docs/screenshots/theme-switcher.jpg) | ![Wallpaper switcher](docs/screenshots/wallpaper-switcher.jpg) |

### Around the desktop

| Lock screen | Notification | Volume | Desktop card |
|---|---|---|---|
| ![Lock screen](docs/screenshots/lock-screen.jpg) | ![Notification card](docs/screenshots/notification.jpg) | ![Volume popup](docs/screenshots/volume-osd.jpg) | ![Desktop card](docs/screenshots/desktop-card.jpg) |

The lock screen shows each screen's own desktop picture over the blurred wallpaper; notifications are cards with a stripe that counts down; the volume, brightness and other popups share the style; and the desktop has a clock and gauges card. More in the feature list below: Alt+Tab with live previews, snap layouts (`Meta+Z`), clipboard history (`Meta+V`), the Kando pie menu, game mode, day and night themes and device batteries.

## Install

```bash
git clone https://github.com/StuartW-Source/workshop-desktop.git ~/workshop-desktop
cd ~/workshop-desktop
./install.sh                 # or: ./install.sh --theme forest
```

Options: `--theme <name>` (the theme to finish on), `--no-packages` (skip the package check),
`--boot-splash` / `--no-boot-splash` (install the Plymouth boot splash without asking, or don't
offer it; by default it asks, since it needs sudo and rebuilds the boot image).

`install.sh` lists any missing packages and asks before installing them (pacman, then paru or
yay for the AUR), backs up your Plasma settings to `backups/<date-time>/`, runs every setup step
below in order, applies a theme and finishes with a health check. It's safe to run again.

Log out and back in once afterwards (the volume popups, lock screen and splash need a fresh
session).
Then put your wallpapers in `~/Pictures/Wallpapers/<theme>/` (one folder per theme; the XP
and Kissa themes paint their own). Optional, once, needs your password: make the login screen follow the
theme with `sudo scripts/workshop-login-sync.sh --auto` (and, if you skipped it during the
install, the boot splash with `scripts/workshop-plymouth.py`).

<details><summary>Packages and the steps it runs</summary>

Repo: python-pyqt6 python-dbus python-pillow python-numpy ttf-ibm-plex ttf-jetbrains-mono
spectacle layer-shell-qt qt6-shadertools qt6-declarative nodejs pacman-contrib cava
power-profiles-daemon gamemode.
AUR: plasma6-applets-panel-colorizer plasma6-applets-kurve-git plasma6-applets-window-title
kwin-effects-better-blur-dx kwin-effect-rounded-corners-git klassy kando-bin konsave tela-circle-icon-theme-git
bibata-cursor-theme-bin.

```bash
scripts/install-cli.sh                  # CLI tools into ~/.local/bin
scripts/workshop-plasmoids.sh           # build and install the Workshop widgets
scripts/workshop-colorizer-presets.py   # Panel Colorizer base preset and island overrides
scripts/workshop-desktops.sh            # four virtual desktops
scripts/workshop-kwin.sh                # blur, popups, Alt+Tab switcher, cube, wobbly, corners
scripts/workshop-shortcuts.py           # cube Meta+Shift+C, wobbly toggle Meta+Shift+W
scripts/workshop-kando.py               # Kando pie menu (Meta+Space)
scripts/workshop-bar.py                 # rebuild the panels (backs up first)
scripts/workshop-launcher-setup.py      # launcher on Meta / Alt+F1, clipboard on Meta+V
scripts/workshop-patch-plugins.sh       # performance patches for two third-party widgets
scripts/workshop-livewall.sh            # animated wallpaper plugin
scripts/workshop-shell.py               # Workshop OSD, lock and log-out screens, splash (--undo)
scripts/workshop-plymouth.py            # boot splash (optional: asks first, needs sudo)
workshop-wallpaper folders              # ~/Pictures/Wallpapers/<theme>
scripts/workshop-cursors.py             # a recoloured cursor per theme
workshop-check --install-autostart      # health check at login
workshop-theme graphite                 # apply a theme
```
</details>

`kwin-effects-better-blur-dx` and `kwin-effect-rounded-corners-git` must be rebuilt after
Plasma updates (KWin only loads effects built for its exact version); the login health check
tells you when, and also when a Plasma update changed the screens Workshop restyles (re-run
`scripts/workshop-shell.py`).

## Themes

| Theme | Look |
|---|---|
| `graphite` | near-black monochrome |
| `mist` | pale grey bar, dark apps |
| `midnight` | navy with a periwinkle accent, twinkling stars |
| `crimson` | wine red with a rose accent, rising embers |
| `forest` | deep green with a jade accent, fireflies |
| `lightning` | storm navy with an amber-gold accent, embers (colours taken from its wallpaper) |
| `amethyst` | indigo with amethyst purple and magenta, sparkles (from its wallpapers) |
| `solar` | a blaze of orange on near-black, violet glow, embers (made by the theme maker) |
| `aurora` | a cyan glow on deep night, warm orange second colour, stars (made by the theme maker) |
| `kissa` | earthy olive and cream, Iosevka, `[ bracketed ]` text islands with `CPU:12%` readouts, numbered desktops (its wallpapers are painted by Workshop) |
| `forever` | gold and steel blue on dark red-brown, embers (made by the theme maker from its wallpaper) |
| `monochromatic` | near-black with teal accents, stars (made by the theme maker from its wallpaper) |
| `portal` | dark olive with a blue accent and an orange second colour, stars (made by the theme maker; one picture spanned across both screens) |
| `xp` | a fun throwback: bottom taskbar, start button and start menu, blue title bars, beige windows |

Switch from the theme button on the bar, the quick panel, or `workshop-theme <name>`. Any theme can also take the Classic
(pills) or Kissa (`[ brackets ]`, text readouts) look: Look in the theme switcher, or
`workshop-theme style classic|kissa|theme`. A switch
is one smooth dissolve of about two seconds: a softly blurred picture of the new theme's wallpaper
fades in over every screen, everything changes underneath (colour scheme, Plasma style, window
decoration, icons, cursor, fonts, bar, widgets, wallpaper and its effect, Kando, Konsole and
Ghostty), and it fades away once Plasma has settled (`--instant` switches without it). Each theme is one file in `presets/themes/` (details in `docs/themes.md`).

- **Delete a theme**: hover a theme in the theme switcher (or the quick panel's theme page) and click
  its ×, then confirm. Everything only that theme uses goes (its files, cursor theme, terminal
  colours, generated presets); its wallpapers folder moves to the Trash; anything another theme
  also uses stays. The theme in use and the last theme can't be deleted. From a terminal:
  `workshop-theme delete <name> --dry-run` lists what would go, `--yes` does it.
- **Make your own**: `workshop-theme-maker <name> --from <folder or pictures>` picks the colours
  from your wallpapers (the dark field for windows and bar, the two strongest vivid colours for
  the accents), checks text stays readable, matches icons and the animated effect, and writes
  the theme; it appears in the theme switcher and quick panel by itself. For example, with your
  pictures in `~/Pictures/Wallpapers/Forever`:

  ```bash
  workshop-theme-maker forever --from ~/Pictures/Wallpapers/Forever --title Forever --dry-run --preview /tmp/forever.png
  workshop-theme-maker forever --from ~/Pictures/Wallpapers/Forever --title Forever
  workshop-theme forever
  ```

  The first only shows what it would pick (and saves a preview strip); the second writes
  `presets/themes/forever.json`; the third applies it. `<name>` is lower case (letters, digits,
  dashes); `--title` is what the switcher shows; `--force` replaces a theme you made before.
- **Day and night**: switch themes by time (`workshop-theme auto on --day mist --night graphite
  --at 07:00 19:00`, or the theme switcher's card).
- **Window corners**: floating windows rounded on all four corners, maximised (and full-height
  tiled) windows on the top two, fullscreen windows square.
- **XP** swaps the bar for a bottom taskbar (start button, window buttons from every screen, a
  light-blue notification area with the Pit Board and a "4:24 PM" clock) and the launcher for a
  start menu with All Programs and a Turn off computer dialog. All its graphics are drawn by the
  scripts; no original artwork is copied. Switching away restores your bar exactly.
- **Alt+Tab, volume/brightness popups, lock screen, log-out screen and login splash** are
  Workshop's own, in the same card style, and follow the theme (XP has its own switcher and
  splash). The lock screen keeps Plasma's own unlocking; only the password card is Workshop's.
- **Boot splash** (optional, needs sudo once): `scripts/workshop-plymouth.py` builds a Plymouth
  splash from the current theme (its wallpaper, the "workshop" mark and an accent bar; XP gets
  its own) and rebuilds the boot image. Run it again after changing theme; `--undo` restores
  the previous one.

## What's on the desktop

- **Bar** (one per screen): desktop dots and window title; clock and media; warning lamps
  (temperature, disk, updates, failed services; click for a card: Storage shows disk use and
  what's taking space with one-click clean-ups, Updates lists what's pending with Update now,
  Failed units opens an overview with each unit's status and log) and
  system readouts (CPU load and temperature, GPU load and temperature, RAM), each with a thin
  bar in the theme's accent that turns amber/red when busy or hot. Click one for its card: the
  value large, a one-minute graph and details (temperatures and clocks; VRAM, power and fan;
  applications, cache, free and swap). On the right: the theme switcher, the wallpaper
  switcher, the quick panel and the tray, which shows only its ⌄ arrow (volume, network and
  app icons are inside it). New application icons default to **Show only in popup** on both
  panels. You can change an app's visibility in System Tray Settings. The user service
  `workshop-tray.service` remembers each ID once and listens for new icons without polling.
  On an existing installation run `python3 scripts/workshop-tray.py --install`.
  Panel Colorizer draws the pill islands with adjustable blur.
- **Media**: track and play/pause on the bar; hover for a card; click for the player with album
  art and live scrubbing (the track plays as you drag).
- **Launcher** (Meta or Alt+F1). Typing on the desktop opens Workshop with your text.
  KRunner remains available through its shortcuts and as the fallback for unmatched searches.
  After Plasma desktop updates, refresh the local Folder View with
  `python3 scripts/workshop-launcher-setup.py --desktop-only` and log in again.
  Add `--undo` to restore KDE's desktop typing. Search apps by name or what they do, folders, recent files,
  `=` calculator (Enter copies), `>` commands. Apps already open come forward. Also a command
  palette: `:heart` finds emoji, `?words` searches the web, `5 km in mi`, `70 f to c` or
  `20 usd in gbp` convert (daily exchange rates), and quick actions ("lock", "night light on",
  "game mode", "forest", "update") show above the apps.
- **Clipboard history** (Meta+V) in the same card style.
- **Shortcut cheat sheet** (Meta+/): every shortcut you have set, Workshop's first, searchable.
- **Launcher extras**: `timer 10m tea` (a notification when it's up), `kill zen` (ends an app;
  Plasma and the session are never offered), `note buy milk` (adds a line to
  Documents/Quick notes.md; `notes` opens it), `scene save work` / `scene` (save and restore the
  open windows).
- **Snap layouts** (Meta+Z, or drag a window to the top middle of the screen): pick a space in
  one of six layouts, then fill the others from your open windows (snap assist).
- **Pit Board** (the quick panel: the toggle-switches button, with your wireless mouse's
  battery level as a small bar beside it):
  - toggles: Do not disturb, night light, mic, output, **keep awake**, **focus session**
    (Do Not Disturb with a countdown), **game mode**; a brightness slider per screen;
  - **device batteries**: mouse, headset, controller, phone (KDE Connect), each with its level;
    the panel's button shows the lowest;
  - notifications, most used apps, shortcuts, power (with a confirmation card);
  - **Sound**: output, input with a live meter, "hear my mic", and a slider for every app;
  - **Workshop settings**: bar blur, animated wallpaper and its strength, pause behind
    maximised windows, pulse with music, the launcher's opening folder, popup animations, day/night themes, game
    mode options, login health check (also `workshop-settings <key> <value>`).
- **Busiest apps**: the CPU, RAM and GPU cards list the five apps using the most, each with an
  End button that asks first.
- **Update guard and snapshots**: the lamps card warns before a KWin update breaks Better Blur and
  Rounded Corners (and offers the rebuild), and lists the newest btrfs snapshots.
- **Hot corners**, **day/night themes that follow sunrise and sunset**, a daily **wallpaper of
  the day** (Wikimedia Commons) with a theme made from it, and per-game game mode settings: all
  in the Pit Board's Workshop settings.
- **Notification centre**: Meta+N, search, and Mute app.
- **Game mode** (Pit Board, `workshop-gamemode`, or by itself when a Steam game goes
  fullscreen): performance power profile, still wallpapers, no blur, Do not disturb, gauges
  hidden (optional) and the game registered with GameMode; everything restored afterwards.
- **Animated wallpapers** (Workshop Live): your image with a slow drift and the theme's effect,
  which pulses with the music that's playing; paused behind fullscreen and maximised windows;
  per-desktop wallpapers that cross-fade as you switch desktops; one wide picture can span both
  screens (wallpaper switcher → Span, or `workshop-wallpaper span <picture>`).
- **Popups** open with the same short scale-and-fade as the launcher.
- **Alt+Tab**: live window previews on a card, the current one ringed in the accent.
- **Volume, brightness and other on-screen popups**: a slim pill with an accent bar.
- **Notifications**: cards with an accent stripe that counts down, and the app icon in a disc.
- **Lock screen**: the password prompt is a card (picture, name, password, media) over the
  blurred wallpaper and clock.
- **Log-out screen**: one card with Sleep, Restart, Shut down and Log out.

## Keyboard shortcuts

| Keys | Does |
|---|---|
| Meta, Alt+F1 | launcher (your dock rises with it) |
| Meta+V | clipboard history |
| Meta+/ | shortcut cheat sheet |
| Meta+N | notification centre |
| Meta+Z | snap layouts for the active window |
| Meta+Space | Kando pie menu |
| Alt+Tab | window switcher |
| Meta+Shift+C | desktop cube |
| Meta+Shift+W | wobbly windows on/off |

## Tools

| Command | Does |
|---|---|
| `workshop-theme` | switch theme, day/night schedule, bar blur |
| `workshop-wallpaper` | set wallpapers (per screen, per desktop), animated on/off |
| `workshop-launcher` | toggle the launcher, clipboard, power card |
| `workshop-settings` | read and change every Workshop setting |
| `workshop-gamemode` | game mode on/off/auto, keep gauges |
| `workshop-controls` | DND, night light, mic, outputs, inputs, mic monitor |
| `workshop-failed-units` | failed system and user services: status, last log lines, how to fix; R refresh, C clear |
| `workshop-theme-maker` | make a theme from wallpapers |
| `workshop-backup` | save your setup to one file, show it, restore it (also `install.sh --restore FILE`) |
| `workshop-batteries` | device batteries: mouse, headset, controller, phone (JSON) |
| `workshop-storage` | what's using disk space (and its clean-up), what's waiting to update (JSON) |
| `workshop-procs` | busiest apps by CPU, RAM or GPU; end an app (JSON) |
| `workshop-awake` / `workshop-focus` | keep the PC awake; a Do Not Disturb focus session |
| `workshop-scenes` | save and restore open windows |
| `workshop-snapshots` | newest btrfs snapshots (snapper) |
| `workshop-potd` | wallpaper of the day and its theme |
| `workshop-doctor` | a bug-report bundle with names and paths blanked |
| `workshop-check` | health check (`--repair` fixes what it can first; at login it repairs by itself) |

Setup scripts you may want again (in `scripts/`):

| Script | Does |
|---|---|
| `workshop-shell.py` | install the Workshop OSD, lock and log-out screens and splash (`--undo`, `--check`) |
| `workshop-plymouth.py` | build and install the boot splash for the current theme (`--preview`, `--undo`) |
| `workshop-corners.py` | window corner rules for your screens (re-run after changing screens) |
| `workshop-login-sync.sh` | make the login screen follow the theme (`sudo`, `--auto`) |

## Tests

```bash
tests/run.sh
```
About 83 standard-library tests in under two seconds, never touching the running desktop:
every script compiles and uses no undefined names, shell and QML syntax, theme files, the
calculator, launcher search, wallpapers, cursors, icons, game mode, XP layout, settings, the
restyled screens (installed and undone in a sandbox), the lock card's interface, the boot
splash, snap layouts, and that the installer covers every step and package.

## Performance

Measured 29 Nov 2026 (Ryzen 7 9800X3D, RX 9070, two 1440p screens), animated wallpaper
showing, 30 s samples:

| | |
|---|---|
| plasmashell CPU | about 2.5 % of one core |
| KWin CPU | about 5 % of one core (compositing the animated wallpaper) |
| plasmashell memory | about 550 MiB |
| Workshop launcher (resident) | about 145 MiB idle (about 180 MiB after a theme switch), no measurable CPU |
| Theme switch | about 2 s (to or from XP about 9 s: the bar is rebuilt), all behind the veil |

How it stays light: sensors update every 1–2 s and stop entirely in game mode; widgets get
theme changes pushed to them instead of polling (tray widgets sleep on an inotify watcher);
animated wallpapers run at 20 fps and stop behind fullscreen or maximised windows; the
visualizer runs at 30 fps and sleeps without audio; slow checks (updates, failed services) run
every 30 and 5 minutes; the launcher stays resident so it opens instantly, and loads the XP
windows only when XP is used. The readout cards' extra sensors (clocks, VRAM, power, fan, cache,
swap) only run while a card is open; snap layouts only watch the pointer while a window is being
dragged; the restyled Alt+Tab, popups, lock and log-out screens cost nothing until they show;
the theme-switch veil's windows exist only during a switch. No widget polls for theme changes
(they follow the colour scheme or a sleeping file watcher).

## Layout

- `plasmoids/` — the Workshop widgets (QML), `plasmoids/shared/` their shared parts and icons
- `scripts/` — setup steps, CLI tools, launcher, theme engine
- `presets/` — themes and the Kando dial theme
- `wallpapers/` — the animated wallpaper plugin
- `kwin/` — the popup animation effect and the Alt+Tab switchers
- `shell/` — the OSD, lock and log-out screens, and the login splash screens
- `tests/` — the test suite
- `docs/` — `themes.md`, `launcher.md`, `live-wallpapers.md`, `changelog.md`, `roadmap.md`

## Going back to stock

`install.sh` backs up your Plasma settings to `backups/<date-time>/` before changing anything.
The restyled screens and the boot splash have their own undo:

```bash
scripts/workshop-shell.py --undo        # Plasma's OSD, lock and log-out screens and splash
scripts/workshop-plymouth.py --undo     # the previous boot splash (asks for sudo)
scripts/workshop-corners.py --undo      # the corner effect's own shaders
```

A konsave archive of the original desktop, if you made one, restores everything else:

```bash
konsave -i backups/stock.knsv && konsave -a stock
systemctl --user restart plasma-plasmashell
```
