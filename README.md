# Workshop desktop

A custom KDE Plasma 6 desktop for CachyOS on Wayland, themed around gauges, gears and anime.
Built in phases; see `docs/` for the notes from each phase.

| Graphite | Mist | Midnight |
|---|---|---|
| ![Graphite](docs/screenshots/graphite.jpg) | ![Mist](docs/screenshots/mist.jpg) | ![Midnight](docs/screenshots/midnight.jpg) |

Full desktops (both screens): [Graphite](docs/screenshots/graphite.jpg),
[Mist](docs/screenshots/mist.jpg), [Midnight](docs/screenshots/midnight.jpg),
[Crimson](docs/screenshots/crimson.jpg), [Forest](docs/screenshots/forest.jpg).

## Layout
- `plasmoids/` — custom widgets (Plasma 6 QML)
- `presets/` — theme presets (Graphite, Mist, Midnight, Crimson, Forest)
- `scripts/` — helper and CLI scripts
- `wallpapers/` — wallpaper config
- `docs/` — notes from each phase
- `backups/` — local config backups (not tracked by git)

## Install
One command (asks before installing any package, backs up your Plasma settings first, and is
safe to re-run):

```bash
./install.sh                 # or: ./install.sh --theme forest
```

It runs the steps below in order, then `workshop-check`. Installing by hand:

Packages:

```bash
sudo pacman -S --needed python-pyqt6 python-dbus python-pillow ttf-ibm-plex ttf-jetbrains-mono spectacle layer-shell-qt qt6-shadertools
```

```bash
paru -S --needed plasma6-applets-panel-colorizer plasma6-applets-kurve-git plasma6-applets-window-title kwin-effects-better-blur-dx kwin-effect-rounded-corners-git klassy kando-bin konsave tela-circle-icon-theme-git bibata-cursor-theme-bin
```

`kwin-effects-better-blur-dx` and `kwin-effect-rounded-corners-git` need rebuilding after Plasma
updates (KWin only loads effects built for its exact version; `paru -S` them again).

### Game mode
Turn it on from the Pit Board (or `workshop-gamemode on|off`), or let it happen by itself: when
a Steam game goes fullscreen, game mode starts, and it ends when the game's last window closes.
While on: performance power profile, still wallpapers, no blur, Do Not Disturb, the bar's gauges
hidden and not sampling, and the game registered with Feral GameMode. Everything goes back to
exactly how it was afterwards. A game mode you turned on yourself stays on until you turn it off.
The automatic part can be switched off in Workshop settings, and "Keep gauges during game mode"
leaves the bar's gauges on (everything else still applies) if you want to watch load and
temperatures while playing.

### Sound
The Pit Board's output toggle opens the **Sound** page: the output with mute and volume (tap its
name to choose another output), the input with mute, volume and a live level meter (tap to
choose another input), **Hear my mic** (plays your input through the output; use headphones),
and a volume slider with mute for every app that's playing. It uses Plasma's own audio module,
so everything updates live.

### Settings
The quick panel's **Workshop settings** row opens one page with everything adjustable: bar
blur, animated wallpaper on/off, wallpaper effect strength (0-150 % of the theme's), pausing
behind maximised windows, the folder the launcher opens on (Recent, All or Files), popup
animations, day/night themes and the login health check. All apply live. From a terminal:
`workshop-settings` (JSON) and `workshop-settings <key> <value>`.

### Tests
```bash
tests/run.sh          # about 0.3 s; -v lists every test
```
Standard library only, and nothing touches the running desktop (HOME is a temporary folder).
Covers: every script compiles and uses no undefined names (the check that would have caught
the theme-switch crash), shell scripts parse, QML syntax (via Qt's `qmlformat`), theme files,
window tint, the day/night schedule, the calculator (sums and refusing unsafe input), launcher
prefixes and recent files, wallpaper memory and live strength, cursor recolouring, that every
icon referenced exists, settings parsing, and that the installer runs every step. Run it after
changing any script.

### Health check
`workshop-check` lists every part with ✓ / ✗ and the fix for anything wrong: packages, KWin
effects actually loading, Workshop widgets, the live wallpaper plugin, the patched visualizer
and Colorizer copies (stale once those packages update), the launcher, the CLI tools and the
theme's cursor set. At login it runs quietly (`--notify`) and only shows a Workshop
notification if something needs attention, saying when Plasma was updated, e.g. "Plasma updated
to 6.9.0: 2 things need attention · rounded window corners isn't loading → paru -S
kwin-effect-rounded-corners-git".

Then, in this order (each step is safe to re-run):

```bash
scripts/install-cli.sh                  # workshop-theme, -wallpaper, -palette, -launcher in ~/.local/bin
scripts/workshop-plasmoids.sh           # build and install the Workshop widgets
scripts/workshop-colorizer-presets.py   # base Panel Colorizer preset and island overrides
scripts/workshop-desktops.sh            # four virtual desktops, 1-4
scripts/workshop-kwin.sh                # Better Blur DX, cube, wobbly windows, rounded corners
scripts/workshop-shortcuts.py           # cube Meta+Shift+C, wobbly toggle Meta+Shift+W
scripts/workshop-kando.py               # Kando dial theme and menu (Meta+Space)
scripts/workshop-bar.py                 # rebuild all panels (backs up first, restarts plasmashell)
scripts/workshop-launcher-setup.py      # launcher on Meta and Alt+F1, autostart
scripts/workshop-patch-plugins.sh       # visualizer and Colorizer: stop their per-second/5 s version checks
scripts/workshop-livewall.sh            # Workshop Live wallpaper plugin (animated wallpapers)
workshop-wallpaper folders              # ~/Pictures/Wallpapers/<theme> folders
scripts/workshop-cursors.py             # a recoloured cursor set per theme
workshop-check --install-autostart      # health check at every login
workshop-theme graphite                 # apply a theme (also places the desktop card)
workshop-theme snapshot                 # optional: save every theme as a konsave profile
```

`workshop-bar.py` deletes every panel and recreates them: a top bar of pill islands and an
auto-hiding dock on each screen. Settings of existing widgets (clock, tray choices, launchers)
are carried over. Use `--dry-run` to see the Plasma script without running it.
`workshop-plasmoids.sh` installs or updates widgets; after updating a tray widget it puts it
back in the tray (Plasma drops it) and restarts plasmashell.

### The bar
Rounded islands made with Panel Colorizer: Workshop spacers (`org.workshop.spacer`) act as
island separators and keep the clock centred. Each theme has its own islands preset
("Workshop <Theme> Islands"); **Workshop Islands** is the base preset before a theme is applied.
Volume and network live in the tray so all status icons are the same size.

Edit the look in `scripts/workshop-colorizer-presets.py`, then re-run it.

## Wallpapers and palette
Put images in `~/Pictures/Wallpapers/<theme>/` (graphite, mist, midnight, crimson, forest, or any folder you
add). Click the wallpaper button in the bar, or use the command line:

```bash
workshop-wallpaper set ~/Pictures/Wallpapers/crimson/Crimson-2-Wallpaper.jpg --screen all --no-palette
```

The palette is derived from the image and pushed to the accent colour, bar, widgets and Konsole.
`scripts/install-cli.sh` links the `workshop-*` commands into `~/.local/bin`.

## Switch themes
Eight themes, each defined in one file under `presets/themes/`:

| Theme | Look | Icons / cursor / font |
|---|---|---|
| `graphite` | near-black monochrome; pill bar, 18 px rounded windows, flat thin gauges | Tela-circle-grey-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `mist` | pale-grey monochrome, same shapes as Graphite | Tela-circle-grey-light, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `midnight` | dark navy, periwinkle accent, same shapes as Graphite | Tela-circle-blue-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `crimson` | deep wine, rose-red accent, same shapes as Graphite | Tela-circle-red-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `forest` | deep green, jade accent, same shapes as Graphite | Tela-circle-green-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `lightning` | storm-night navy, amber-gold accent, drifting embers (from its wallpaper) | Tela-circle-yellow-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `amethyst` | deep indigo, amethyst purple and magenta, sparkles (from its wallpapers) | Tela-circle-purple-dark, Workshop cursor, IBM Plex Sans + JetBrains Mono |
| `xp` | a fun throwback: glossy blue title bars, beige windows, blue taskbar strip, green accent, rolling hills | Tela-circle-blue, white cursor, Verdana (titles Trebuchet MS bold) + Liberation Mono |

Garage, Neon Tokyo and Blueprint were retired (removed; they are in the git history).

**XP** steps outside the Workshop style on purpose and turns the whole desktop into an
early-2000s look. Everything is drawn by the scripts (no original artwork, logos or photos are
copied):
- one **bottom taskbar** per screen instead of the top bar and dock: a green **start** button,
  glossy blue window buttons for every open window on every screen, and a light-blue
  notification area with colour tray icons, the **Pit Board** and a "4:24 PM" clock;
- the **start menu** (start button or Meta): your name on a blue header; the browser, files and
  your most used apps on the left; My Documents, My Recent Documents (your recent files), My
  Pictures, My Music, My Computer, Control Panel, Help and Support, Search and Run on the right; All Programs with cascading category menus; Log Off and
  Turn Off Computer. Typing still searches, with `=sums`, `>commands` and recent files;
- a **Turn off computer** dialog (Stand By, Turn Off, Restart) in place of the power card;
- blue title bars with a red close button (Aurorae), beige windows, Tahoma (Wine's free
  version, linked for your user) with Trebuchet MS titles, a white cursor, a black console,
  and no desktop card.
Switching to another theme rebuilds the Workshop bar and dock exactly as they were (they're
saved when XP is applied), and puts the decoration, borders, corners and fonts back.

Each theme has its own cursor (Bibata Modern recoloured by `scripts/workshop-cursors.py`: light
with a tinted outline on the dark themes, dark on Mist; built on the first switch). Midnight,
Crimson and Forest also tint app windows slightly toward their accent (`"windowTint"` in the
theme JSON), so apps look part of the theme rather than near-black. Icons in the launcher,
quick panel and cards are Workshop's own line set (`scripts/workshop-icons.py`).

Switch from the lamp buttons in the bar, or from a terminal:

```bash
workshop-theme graphite
```

`workshop-theme blur 0-15` blurs the bar between the pills (also a slider in the quick panel;
0 = off; the pills themselves stay solid). Also: `list`, `current`, `build`
(regenerate the colour schemes, Klassy and Colorizer presets without applying) and `snapshot`
(save each theme as a konsave profile `workshop-<name>`). If the Workshop bar is missing, a
theme switch rebuilds it. Put images in
`~/Pictures/Wallpapers/<theme folder>` to have a theme change the wallpaper too.
A switch takes about 2 s, under a cross-fade. Konsole and Ghostty follow the theme too.

**Day and night:** switch theme automatically by time, from the theme switcher's "Day and
night" card or a terminal (a user systemd timer; a theme picked by hand stays until the next
switch time):

```bash
workshop-theme auto on --day mist --night graphite --at 07:00 19:00
workshop-theme auto off
```

**Lock and login screens:** the lock screen shows the theme's wallpaper (it already uses the
theme's colours and font) and follows every switch. The login screen needs root once:

```bash
sudo scripts/workshop-login-sync.sh --auto
```

That copies your colours, fonts, cursor, Plasma style and the lock-screen wallpaper to Plasma
Login Manager, and with `--auto` repeats it after every theme or wallpaper change (`--no-auto`
undoes that; without it, it syncs once).

## Live wallpapers
Wallpapers are shown by the **Workshop Live** plugin (`wallpapers/org.workshop.livewall`): your
still image with a slow drift and a subtle effect per theme: Graphite a soft light sweep, Mist
drifting haze, Midnight twinkling stars, Crimson rising embers, Forest fireflies. Effects run at up to 24
fps on the GPU and stop completely while a fullscreen window (or a maximised one) is on that
screen.

```bash
workshop-wallpaper live off   # plain still wallpapers; `live on` to animate again
```

**Per-desktop wallpapers:** with more than one virtual desktop, the wallpaper picker shows a
"This desktop" switch; the wallpaper then cross-fades as you change desktop. Each theme
remembers its per-desktop picks. From a terminal:
`workshop-wallpaper set <image> --desktop current|N`, `workshop-wallpaper desktops [clear]`.

## Launcher
Press **Meta** on its own (or Alt+F1): a centred search card (layer-shell overlay) with folder
chips (Recent, All, Internet, Games, ...) and your most-used apps. Type to search names and what
apps do; Left/Right changes folder, Up/Down moves, Enter launches, Esc or click outside closes.
With no match, Enter hands the text to KRunner.

- `=2^10+sqrt(16)` (or plain arithmetic like `12*7`) shows the answer; Enter copies it.
- `>command` runs a command in the background; the second row runs it in a terminal.
- Recent files and folders appear under the apps, and in the Files folder.
- **Meta+V** opens clipboard history in the same card: type to filter, Enter copies.

```bash
scripts/workshop-launcher-setup.py
```

Undo with `scripts/workshop-launcher-setup.py --undo`. Details: `docs/launcher.md`.

## Performance
Measured 27 Nov 2026 on Graphite, idle, nothing playing (Ryzen 7 9800X3D, RX 9070, two 1440p
144 Hz screens):

| | Workshop | Stock desktop |
|---|---|---|
| plasmashell CPU (one core) | 0.9 % | 0.5 % |
| KWin CPU (one core) | 1.8 % (incl. blur and rounded corners) | 1.2 % |
| plasmashell memory | 510 MiB | 450 MiB |
| Workshop launcher (resident) | 185 MiB, no measurable CPU | — |
| Theme switch, with cross-fade | about 2.2 s | — |
| Bar blur change | 0.1 s | — |

How it stays light: sensors update every 1–2 s and needles/rings only move when a reading
changes by 1 % or more; desktop dots, quick panel and wallpaper picker spawn nothing while idle;
widgets get theme changes pushed to them (a config stamp) instead of polling; the visualizer
sleeps when there's no audio (`scripts/workshop-patch-plugins.sh` stops it, and Panel Colorizer,
re-checking their own versions every few seconds; re-run after those packages update). Details: `docs/audit-2026-11-27.md`.

## Original desktop archive
The Workshop is the only desktop now: the "restore stock" option and `workshop-theme stock` were
removed, along with the konsave `stock` profile. One archive of the original CachyOS desktop is
kept in `backups/stock.knsv` (not tracked by git). To go back to it, by hand:

```bash
konsave -i ~/workshop-desktop/backups/stock.knsv
konsave -a stock
systemctl --user restart plasma-plasmashell
```

Then log out and back in. `workshop-theme <name>` brings the Workshop back (it rebuilds the bar).
