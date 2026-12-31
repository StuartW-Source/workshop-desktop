# Tweaks after Phase 6 (2026-11-27)

## GPU gauge
New widget `org.workshop.gpu` ("boost" gauge): GPU load (`gpu/gpu0/usage`, 1 s) on the main
needle, VRAM use (`gpu/all/usedPercent`, 2 s) on the second needle, BOOST light at 95 %.
In the bar between the tachometer and the temperature gauge; on the desktop right of the fuel
gauge (the gear clock moved right to x = 1220).

## Bar gauges
- Readouts are left-aligned right next to their dial (the fixed width, which stops islands
  shifting, now sits after the text instead of before it).
- Temperature gauge: shows both readings, CPU in the main needle colour and GPU in the second
  needle colour. The second needle is thicker in the bar dial.

## Music island
- The music widget hides when no player is running (`showWhenNoMedia=false`); the visualizer
  hides after 5 s of silence (`hideWhenIdle`). With nothing playing the island disappears.
- Visualizer: bar style (`visualizerStyle=0`; the default draws a thin wave line), bars grow
  from the middle (`centeredBars`), so they sit inside the island; 140 px. Hides after 2 s of
  silence (`idleTimer=2`, was 5), with lighter noise reduction (55) so the bars fall to zero
  sooner once a player stops: hidden about 2-3 s after the player closes. A pause longer than
  2 s also hides it.
- Both widgets get padding on both sides, so whichever one is showing on its own still fits
  inside the island.
- Checked with music playing: bars centred inside the island on both bars.

## Window title
Sizes to the title up to 360 px, then ends in "…" (`lengthKind=2`, `elidePos=3`).

## Clock centring
Plasma's spacer centres the middle group from widget size hints, but Panel Colorizer pads islands
with layout margins, which it left out: the clock sat 84 px left of centre and moved 13 px with
the title. New widget `org.workshop.spacer` (a drop-in for `org.kde.plasma.panelspacer`, same
config keys) adds those margins, and an island gap hides itself when one side has nothing
visible (e.g. the music island hidden), so it can't push the clock over. All bar spacers use it,
and Colorizer's `islandSeparatorWidget` points at it.
Measured: clock island centred within 2 px on both screens, no movement between a short and a
360 px title.

## Fuel gauge → RAM
`org.workshop.fuel` now shows RAM in use (`memory/physical/usedPercent`, 2 s), 0-100 %, amber
75-90 %, red zone and RAM light from 90 %. Desktop readout: used / total. Disk space is still
watched by the DISK warning lamp.

## Ghostty
`workshop-theme` writes `~/.config/ghostty/themes/workshop-<theme>` (same colours as the Konsole
scheme), points `theme =` in `config.ghostty` at it and sends SIGUSR2 so open windows reload.
Your own theme (Blue Matrix) is saved the first time and restored by `workshop-theme stock`.
Backup of the config: `backups/config.ghostty.before-themes`.

## Right side decluttered (two islands)
- **Dash island:** warning lamps (only the lit ones; the widget hides when all is clear) then
  the four gauges. Self-hiding widgets get padding on both sides, and the outermost fixed widgets
  pad the outer edges, so the island fits whether lamps show or not.
- **Tray island:** theme switcher and wallpaper picker are now tray applets
  (`X-Plasma-NotificationArea`). The theme switcher shows one lamp in the current theme's colour
  and opens a list popup; directly in a panel it still draws the row of lamps. Shown: theme,
  wallpapers, volume, network. Everything else (Claude, MouseForge, MicForge, Nextcloud,
  Cachy-Update, Kando, display, mic indicator, …) is in the ⌄ overflow (`TRAY_SHOWN` /
  `TRAY_HIDDEN` in `workshop-bar.py`).
- The wallpaper picker finds its screen from its own position (in the tray,
  `Plasmoid.containment` is the tray's containment, not the panel), matched against the screen
  geometries `workshop-wallpaper status` now reports.
- Plasma drops a tray applet from the tray config when its package is updated while plasmashell
  runs. `workshop-plasmoids.sh` now runs `workshop-bar.py --tray-fix` after updating one.

## Pit board (info tray)
New tray applet `org.workshop.pitboard`, first in the tray.
- **Tray icon:** a mouse with a battery bar on its right (green, amber below 30 %, red below
  15 %, when the icon itself also turns red and the tray flags it as needing attention). Without
  a wireless mouse it is just the mouse icon.
- **Popup:** CPU (model, load, temperature, clock), GPU (model, load, junction temperature, VRAM,
  clock, power via `gpu/gpu0/power1`), memory (RAM, swap), storage (each mounted filesystem,
  found with `findmnt`, as `disk/<uuid>`), network (down/up, interface and IP), devices (mouse
  battery), system (host, uptime, kernel, Plasma, pending updates).
- **Cost:** its sensors only run while the popup is open (1 s). Closed, it only runs
  `mouseforge battery` every 5 minutes (30 s while open). CPU model, IP and drive list are read
  on opening; updates at most every 10 minutes. Each widget measured alone in
  `plasmawindowed`: GPU gauge 0.27 %. Plasmashell's main thread at idle: 0.65 %.
- The install script's automatic tray repair had a path bug (fixed): it now resolves
  `scripts/` before changing into `plasmoids/`.

## Gauges tighter, dual needles colour-coded
- Bar readouts are sized for two digits and a unit ("88%"); values of 100 or more drop the unit
  ("100") so they fit. Island widget spacing 6 → 3 px.
- The second needle (GPU temperature on the coolant gauge, VRAM on the GPU gauge) uses a colour
  that contrasts with the main needle in every theme: Garage amber/cyan, Neon pink/cyan,
  Blueprint white/orange. It is thicker on the desktop dials. Desktop readouts colour each value
  like its needle (StyledText); the GPU dial's title is a colour legend ("GPU · VRAM").
- Wallpaper palette pushes no longer change the second needle colour.

## Desktop dots, no Kickoff
- The bar's left island is now four dots (`org.workshop.desktopdots`) and the window title.
  The current desktop is a short pill in the theme accent; others are faint dots in the bar's
  text colour. Click to switch, scroll to step.
- Kickoff and the gear shifter are off the bar. `workshop-desktops.sh` now makes four desktops
  named 1-4 (extra desktops are removed; KWin moves their windows).

## Quick panel (was the pit board), wallpapers per theme, dots fix
- The pit board's popup no longer shows system information. It is a quick panel: your most-used
  apps (`workshop-launcher top`; launching from here counts as use via `workshop-launcher
  launch`), and tiles for Settings, Files, Terminal, All apps (the launcher), Theme (switch in
  place), Wallpaper (current theme's folder), Screenshot and Lock. The tray icon still shows the
  mouse battery.
- Wallpaper picker (tray) and the quick panel's Wallpaper page show only
  `~/Pictures/Wallpapers/<current theme>` as rounded thumbnails (`shared/WallpaperGrid.qml`).
  Clicking one sets the wallpaper only (`--no-palette`): the theme and its colours stay.
- Desktop dots: the whole widget is one click target (nearest dot wins), and switching goes
  through KWin's D-Bus `VirtualDesktopManager.current` as well as `requestActivate`.

## Dots fixed for real, card bottom-left, per-theme wallpaper memory
- Desktop dots: `VirtualDesktopInfo.requestActivate()` throws in Plasma 6.8, which aborted the
  click handler before the D-Bus switch ran. The widget now only switches through KWin's D-Bus
  (`VirtualDesktopManager.current`). Verified with real clicks from a virtual mouse
  (`/dev/uinput`): dot 3 switched to desktop 3, dot 1 back.
- Glance card moved to the bottom left of DP-2 (80, 1030). Its temperature ring is the CPU's
  hottest sensor (`cpu/all/maximumTemperature`, Tctl on the 9800X3D), now labelled "CPU °C".
- Each theme remembers the wallpaper last picked while it was active
  (`~/.config/workshop/theme-wallpapers.json`: "all" plus any per-screen picks). Switching to a
  theme restores it; only with no remembered pick does it use the folder's first image.
  `workshop-wallpaper set ... --no-remember` skips recording.

## Theme switch timing (Midnight, with fade)
3.6 s total: fade 2.5 s (screenshot 0.4, fixed waits 1.4, fade 0.7), Klassy reload 0.5 s,
everything else about 0.6 s. Switching between Blueprint (dashboard) and a minimalist theme
(glance) adds about 3 s for the desktop widget swap.

## Rounded maximised windows, roomier blur slider
- Klassy always squares maximised windows, so the KDE Rounded Corners KWin effect
  (`kwin4_effect_shapecorners`) now rounds windows as KWin draws them: 18 px like Klassy,
  maximised and tiled windows included (their top corners curve under the pill bar), fullscreen
  left square, the effect's own outlines off and Klassy's shadows kept. It also rounds apps
  with their own title bars (Electron). Settings in `scripts/workshop-kwin.sh` (`[Round-Corners]`).
- The CachyOS repo build (0.11.0) was built for KWin 6.8.1 and KWin 6.8.3 refused it, so it's
  built from the AUR (`kwin-effect-rounded-corners-git`). Rebuild after Plasma updates.
- Quick panel: the blur slider has its own "Bar" section and a taller row; the panel is taller.

## Tray tidy-up
- Wallpaper tray icon: a monochrome line icon ("photo", in the bar's text colour) instead of
  the icon theme's colourful disc.
- Network moved into the ⌄ overflow (`TRAY_SHOWN` / `TRAY_HIDDEN`); the tray fix now enforces
  the shown and hidden lists exactly, so items moved to the overflow leave the bar.
- Mouse battery bar in the quick-panel tray icon is wider (40 % of the icon, at least 8 px).

## Theme icons
New shared `plasmoids/shared/ThemeSwatch.qml`:
- **Tray glyph:** the circular "appearance" symbol (left half filled, right half open) in the bar's
  text colour, like the other monochrome tray icons. Also on the quick panel's Theme tile.
- **Theme swatches:** a disc split down the middle, the theme's background on the left and its
  accent on the right, hairline rim, accent ring on the current theme. Used in the theme
  switcher popup (now a top-aligned grid of tiles, matching the quick panel) and the quick
  panel's Theme page.

## Fix: theme switching from the bar
Removing the `stock` command also removed the fade overlay's `FADE_QML` constant (it sat right
after `stock()`), so every switch with the cross-fade crashed with a NameError: the theme
switcher, the quick panel and `workshop-theme <name>`. Only `--no-fade` still worked, which is
what the later checks used. Restored; all scripts scanned for other undefined names (none).
Verified with real clicks: switcher → Midnight, quick panel → Graphite, both cross-faded.

## Power options (2026-11-28)
Quick panel: a "Power" row with Restart and Shut down (pill buttons; the icon turns the warning
colour on hover). Each opens the themed confirmation card (see `docs/launcher.md`). The tray
popup's minimum size is now 480 x 680 to fit it.

## Quick toggles and notification centre (2026-11-28)
- Notifications and the volume/brightness popups already use the Workshop style (rounded frames
  in the theme colours from the generated Plasma style), so they were left as they are.
- Quick panel, top: four pill toggles backed by `scripts/workshop-controls.py`:
  - Do not disturb: Plasma's own setting (`plasmanotifyrc [DoNotDisturb] Until`, written with
    `--notify` so it applies live; a D-Bus inhibit would end with the calling process).
  - Night light: KWin constant mode at 4200 K (`kwinrc [NightColor]`, with `--notify`).
  - Mic: mute / unmute the default source (pactl).
  - Audio output: shows the current output; opens a page listing every output, and choosing one
    makes it the default and moves what's playing to it.
  On = filled with the accent tint.
- Notification centre: the latest two notifications (Plasma's history model,
  `org.kde.notificationmanager`) with app icon, summary, body, age and a close button; clicking
  one runs its default action. "All" opens a scrolling page; "Clear" clears the history. The
  section hides when there's nothing to show.
- Tray popup minimum height raised to 880 px for the new sections.

## Media card (2026-11-28)
`plasmoids/org.workshop.media` replaces plasmusic-toolbar on the bar. Bar: a pill with
play/pause and "track · artist". Hover: a card with album art, track, artist and progress.
Click: the full player: large rounded art, track, artist · album, seekable progress bar with
times (live scrubbing, like a DAW: while you drag, the track plays from wherever the playhead is, through absolute MPRIS SetPosition seeks at most every 80 ms; a paused track plays while you scrub and pauses again on release), previous / play-pause / next, and the player's name (click to bring it forward). Uses
Plasma's own MPRIS model (`org.kde.plasma.private.mpris`), follows the theme, updates the
position once a second only while playing and visible, and hides when no player has a track.

## Launcher extras and clipboard history (2026-11-28)
Calculator (`=`), commands (`>`), recent files and a Meta+V clipboard history card. See
`docs/launcher.md`.

## Lock and login screens (2026-11-28)
- Lock screen: in Plasma 6 its QML comes from the desktop shell package (look-and-feel
  lockscreens are ignored as "outdated"), so restyling the clock would mean shadowing the whole
  shell package, which would go stale with Plasma updates. Instead it shows the theme's
  wallpaper (`kscreenlockerrc [Greeter][Wallpaper][org.kde.image][General] Image`, written by
  every `workshop-wallpaper set` for all screens or screen 0, so theme switches update it). Its
  colours, accent and font already follow the theme (same kdeglobals). Checked with
  `kscreenlocker_greet --testing`.
- Login screen (Plasma Login Manager, no custom QML themes): `scripts/workshop-login-sync.sh`,
  run with sudo, does what System Settings' "Apply Plasma settings" does (kdeglobals, plasmarc,
  kcminputrc into `/var/lib/plasmalogin/.config`, cache cleared), plus the Workshop Plasma style
  and the lock screen's wallpaper (`/etc/plasmalogin.conf [Greeter] WallpaperPluginId` and
  `[Greeter][Wallpaper][org.kde.image][General] Image`; backed up once to
  `plasmalogin.conf.workshop-bak`). Files are read as you and written as `plasmalogin`.
  `--auto` installs a root-owned copy in `/usr/local/lib/workshop/` and a systemd path unit
  watching `~/.config/workshop/theme` and `kscreenlockerrc`. Not run by me (needs your sudo).

## Day and night themes (2026-11-28)
`workshop-theme auto on|off [--day T --night T --at HH:MM HH:MM]`, settings in
`~/.config/workshop/autotheme.json`. A user timer (`workshop-autotheme.timer`) fires at both
times, 20 s after login and after a missed switch (Persistent); `auto tick` applies the theme
due once per period, so a theme picked by hand stays until the next switch time. The theme
switcher popup has a "Day and night" card: on/off, click a theme pill to cycle (right-click
back), − / + moves a time by 30 minutes; edits save 1.2 s after the last click. Tested: a
switch scheduled a minute ahead fired on time and cross-faded Forest → Midnight.

## Icons, cursors and window tint (2026-11-28)
- Icons: `scripts/workshop-icons.py` draws 37 line icons on a 24 px grid with 1.8 px round
  strokes (`plasmoids/shared/wi-*.svg`; `preview <png>` renders a contact sheet). They're black
  and drawn with `Kirigami.Icon { isMask: true }`, so they take each theme's colours. Used for
  the launcher's folder chips, search field and calculator / command rows (accent colour), the
  clipboard and power cards, the quick panel's toggles, shortcut tiles, power and blur rows,
  the theme switcher's day/night card and the wallpaper button. App icons stay as they are.
  Small toolbar buttons (back, close, clear) still use the icon theme.
- Cursors: `scripts/workshop-cursors.py` recolours Bibata Modern Ice's Xcursor images: each
  pixel's brightness picks between the theme's `cursorColours.outline` and `.body`, alpha and
  anti-aliasing kept; sizes up to 48 px (about 5 MB per theme, 2 s for all five). Installed to
  `~/.local/share/icons/Workshop-Cursor-<Theme>` and linked from `~/.icons`: Plasma's cursor
  list (and `plasma-apply-cursortheme`) only looks there. A theme switch builds a missing set
  first; the login sync copies the current one.
- Window tint: `"windowTint"` (Midnight 0.07, Crimson 0.05, Forest 0.07) mixes the window,
  view, button and header colours toward the accent when a theme loads, so the colour scheme,
  Klassy title bars and terminals all get it. Fix found on the way: `plasma-apply-colorscheme`
  skips a scheme whose name is already set even when its colours were rebuilt, so the switch
  now clears the stored name first. Checked in Dolphin on all five themes (sampled colours match
  the scheme).

## Popup animations, installer, health check (2026-11-28)
- `kwin/workshoppopups`: a scripted KWin effect (installed by `workshop-kwin.sh` to
  `~/.local/share/kwin/effects`). Bar popups, menus, notifications and on-screen displays open
  with scale 0.96 → 1 plus a fade (OutCubic, 160 ms) and close to 0.97 (InCubic, 120 ms), the
  same motion as the launcher and its cards; tooltips and other small popups only fade. Stock
  Sliding popups and Fading popups are switched off (they'd grab the same windows). Durations
  follow Plasma's animation speed setting. Verified with a log line that bar popups take the
  scale path, and with a slowed-down capture.
- `install.sh`: packages (lists what's missing and asks; pacman, then paru or yay), backup of
  the main Plasma config files to `backups/<date-time>/`, then every setup step in README
  order, the theme, and `workshop-check`. Ran end to end on this machine with `--no-packages`:
  18 s, all checks green, bar rebuilt correctly.
- `scripts/workshop-check.py` (`workshop-check`): see the README. Effects are checked with
  KWin's `isEffectLoaded`, so an effect built for an older KWin shows as not loading. Patched
  widgets compare the packaged version with the patched copy's. `--notify` remembers the
  Plasma version (`~/.config/workshop/check-state.json`) to say when an update happened.
  Tested by unloading the popup effect and faking an older Plasma version: the report and the
  login notification both named the problem and the fix.

## Settings page and tests (2026-11-28)
- `scripts/workshop-settings.py` (`workshop-settings`): one place to read (JSON) and change
  the Workshop settings: `barBlur`, `live`, `liveStrength` (new: `~/.config/workshop/live.json`,
  a % of each theme's own effect intensity, applied to every screen without reloading the
  image), `pauseOnMaximized`, `launcherFolder` (new: `~/.config/workshop/launcher.json`, read
  each time the launcher opens), `popupAnimations` (off restores Plasma's Sliding and Fading
  popups), `autoTheme`, `loginCheck`. Every setter was round-tripped against the live desktop.
- Quick panel: the Bar section became a "Workshop settings" row; its page has Bar, Wallpaper,
  Launcher and Desktop sections with pill switches, sliders (applied 180-250 ms after you stop
  dragging) and Recent / All / Files chips. Tested with clicks: choosing Files made the
  launcher open on Files; the health-check switch removed and restored its autostart entry.
- `tests/test_workshop.py`, run with `tests/run.sh`: 33 tests, about 0.3 s, standard library
  only, HOME pointed at a temporary folder. The undefined-name check uses Python's own symbol
  tables (`symtable`); renaming `FADE_QML` (the bug that once broke every faded theme switch)
  makes it fail. Made testable on the way: the launcher's recent-files skip list is now a
  constant (`SKIP_PREFIXES`).

## Pit Board out of the tray (2026-11-28)
Inside the system tray, every popup gets the tray's own header, whose back arrow returns to
the tray's item list: from any Pit Board page it left the Pit Board altogether. The Pit Board is
now its own applet at the end of the tray island (`BAR_LAYOUT`; `TRAY_REMOVED` keeps it out of
every tray, including on `--tray-fix`), sized like the tray icons. Its main page is the top level,
with no back arrow; pages keep a stack, so each page's ← goes one page up. The popup's height
now follows the page showing (the notification and wallpaper lists get fixed heights), so the
main page has no empty space under it.

## Game mode (2026-11-28)
- `scripts/workshop-gamemode.py` (`workshop-gamemode on|off|toggle|status|auto on|off`). On:
  saves the power profile, animated-wallpaper setting, Do Not Disturb and whether Better Blur DX
  is loaded to `~/.config/workshop/gamemode.json` (first, so an interrupted switch can still be
  undone), then sets performance, still wallpapers, unloads the blur effect, turns on DND, sets
  `gameMode` in palette.json (theme switches keep it) and bumps the widgets. Off restores each
  one as saved.
- Gauges (tachometer, GPU, coolant, fuel): `Plasmoid.status` Hidden and every `Sensors.Sensor`
  `enabled: false` while `workshopPalette.gameMode`, so they stop sampling, not just drawing.
- Automatic: `scripts/workshop-gamewatch.js`, a KWin script the resident launcher loads at start,
  reports windows that go fullscreen and when a process's last such window closes
  (`gameWindow(pid, started)` on org.workshop.Launcher). `workshop-gamemode game-started PID`
  turns on only if the process, or one of its parents, has Steam's app id in its environment
  (`SteamAppId`, `STEAM_COMPAT_APP_ID`, `SteamGameId`; not Big Picture's 769), and registers it
  with Feral GameMode (`RegisterGameByPID`). `game-ended` only undoes an automatic game mode.
- Pit Board: a full-width Game mode toggle under the other four; Workshop settings: "Game mode
  for Steam games" (`gameModeAuto`).
- Tested: on/off restores Balanced → Balanced, live wallpaper, blur, DND; a fullscreen test
  window with `SteamAppId` set started and ended it by itself; one without was ignored; the
  Pit Board toggle by click.

## Game mode: keep gauges; Sound page (2026-11-28)
- Game mode option `hideGauges` (`workshop-gamemode gauges hide|show`, Workshop settings "Keep
  gauges during game mode"): with it off, the palette flag isn't set, so the gauges stay and keep
  sampling; the power profile, wallpapers, blur and DND still change. Changing it while game mode
  is on applies at once. Same for manual and automatic game mode.
- Sound page (`mixer`): built on Plasma's audio QML module (`org.kde.plasma.private.volume`):
  `PreferredDevice.sink` / `.source` for the defaults, `SinkInputModel` for the apps,
  `VolumeMonitor` for the input meter (only while the page is showing), volumes written straight
  to the PulseAudio objects (65536 = 100 %). App names and icons from the stream's properties.
  New `inputs` page lists `SourceModel`; choosing one runs `workshop-controls source NAME`.
  "Hear my mic": `workshop-controls monitor on|off` loads / unloads a `module-loopback`
  (25 ms) tagged `media.name=WorkshopMicMonitor`; `state` reports it.
- Tested with clicks: Spotify 74 % → 50 % → muted → unmuted → 75 %, checked with pactl; input
  chooser and back. The mic monitor was tested from the command line only (not switched on from
  the page, to avoid feedback through speakers). The level meter wasn't seen moving (the mic was
  silent during the test).
- Easy Effects preset switching is left out: Easy Effects isn't installed (only an old preset
  folder remains).

## Corners by window state; a direct theme switch (2026-11-28)
- Corners: floating windows round on all four corners, maximised and full-height tiled windows
  only on the top two, fullscreen square. The rounded-corners effect can only round all four
  and its shader can't tell maximised from floating (both have shadows), so
  `scripts/workshop-corners.py` writes copies of its two shaders to
  `~/.local/share/kwin/shaders` (KWin reads those first) that keep square bottoms on windows at
  least as tall as the shortest screen minus 120 px. `workshop-kwin.sh` runs it; re-run after the
  effect updates or screens change (`--undo` removes the copies). Klassy:
  `RoundAllCornersWhenNoBorders=true`, no borders. XP turns the effect off (its frame draws its
  own corners); the health check skips it there.
- Theme switch: measured 0.8 s of work, but a 2 s frozen desktop. The freeze was the
  cross-fade cover (screenshot ~0.5 s, held while switching, 0.6 s settle, 0.5 s fade): it's now
  opt-in (`--fade`); switches are direct. The hitch after it was plasmashell busy for ~2 s of
  CPU. The biggest part (~0.8 s) was the refresh stamp written into every widget's config (each
  write saves Plasma's applet config): widgets now re-read the palette and theme when the colour
  scheme changes, which Plasma tells them anyway (`WorkshopPalette`, 400 ms after the change);
  the stamp is only used by game mode, for the four gauges. Klassy and a full KWin reconfigure
  only run when the decoration really changes (never between Workshop themes; window colours
  follow the colour scheme); fonts are only re-sent to apps when they differ (only XP's do); the
  blur effect is only reconfigured when its strength changes. Result: plasmashell 1.2-1.4 s of
  CPU per switch (was 2.0-2.3 s), nothing frozen.

## Window switcher, OSD, log-out screen, splash, snap layouts (2026-11-28)
- **Alt+Tab**: a KWin window switcher in the launcher's card style (`kwin/switcher`,
  `org.workshop.switcher`): live previews with rounded corners, the current one ringed in the
  accent, its title large at the top. XP gets its own (`kwin/switcher-xp`): a blue box of app
  icons with the title in a sunken strip. Installed by `workshop-kwin.sh`; the theme file's
  `switcher` key picks one (it rides on the decoration reload, so it costs nothing extra).
- **On-screen displays** (volume, brightness, mic, keyboard layout, power profile): a pill with
  the icon in an accent disc, a slim accent track and the value in the theme's monospace font
  (`shell/osd`). Plasma's OSD QML module is copied with the Workshop QML in
  `~/.local/share/workshop/qml` (its compiled part linked to Plasma's own) and plasmashell alone
  is pointed at it with `QML_IMPORT_PATH` in a systemd drop-in. Needs plasmashell to restart once.
- **Log-out screen**: the desktop dimmed and blurred behind one card: picture, name, Sleep /
  Restart / Shut down / Log out tiles and Cancel; with a countdown, only the asked-for action
  (`shell/logout`). A Workshop shell package holding only `logout/` is used by Plasma's greeter
  alone (`PLASMA_DEFAULT_SHELL` in a per-user D-Bus service file).
- **Splash**: the theme's wallpaper, blurred and darkened, with "workshop" and a slim accent bar
  that fills as Plasma starts; XP: black, a "Workshop xp" wordmark and the three sliding blocks
  (`shell/splash`, `shell/splash-xp`; the theme file's `splash` key). The wallpaper comes from
  `~/.local/share/workshop/splash-wallpaper`, a link kept with the lock screen's image.
- All of these follow the colour scheme, so they change with the theme by themselves.
  `scripts/workshop-shell.py` installs them (`--undo`, `--check`); `workshop-check` reports when
  a Plasma update changed what they replace.
- **Snap layouts** (Meta+Z, or drag a window's title to the top middle of the screen): a strip
  of six layouts drops down under the bar; pick a space (arrows and Enter, a click, or drop the
  window on it). Then snap assist offers the other windows on that screen for each remaining
  space. The KWin side (`scripts/workshop-snap.js`: shortcut, drag detection) reports to the
  launcher, which draws the overlay (`scripts/workshop-snap.qml`) and moves windows with
  one-shot KWin scripts. While no window is dragged the pointer handler returns at once.
  (A KWin QML script was tried first; windows created by KWin scripts didn't appear here.)
- New Workshop icon `wi-logout`.

## Lock screen and boot splash (2026-11-28)
- **Lock screen**: the password prompt is a Workshop card over Plasma's blurred wallpaper and
  clock: picture (or initial), name, a pill password field with a round accent unlock button,
  messages ("Unlocking failed", Caps Lock), media controls; Sleep / Switch user underneath
  (`shell/lockscreen/MainBlock.qml`). Everything else, including authentication, is Plasma's
  own lock screen, copied fresh from Plasma into the Workshop shell package by
  `workshop-shell.py`; the health check flags it when a Plasma update changes those files.
  KWin starts the lock screen greeter with its own environment, so `PLASMA_DEFAULT_SHELL` is set
  in a drop-in for `plasma-kwin_wayland.service` (from the next login). Tried in the greeter's
  test mode (`kscreenlocker_greet --testing --shell org.workshop.desktop`): the card, and a wrong
  password giving "Unlocking failed".
- **Boot splash**: `scripts/workshop-plymouth.py` builds a Plymouth script theme from the
  current theme (blurred, darkened wallpaper; "workshop" in the theme's monospace font with the
  accent dot; an accent progress bar; a pill password field if a disk password is asked for).
  Under XP: black, "Workshop xp" and three blue blocks sliding through a rounded box. It's built
  as you, then installed with sudo (copied to `/usr/share/plymouth/themes/workshop`, made the
  default, boot image rebuilt with `limine-mkinitcpio`). `--preview` draws a picture of it;
  `--undo` goes back to the previous theme (recorded in `~/.config/workshop/plymouth-previous`).
  It can't follow theme switches by itself (it lives in the boot image).
- The Limine boot menu was left alone (it boots straight through).

## Bar readouts instead of dials (2026-11-28)
The car-dial mini gauges on the bar were hard to read at bar size and didn't say which reading
was which. They're now labelled readouts in the theme's monospace font
(`plasmoids/shared/CompactReadout.qml`): `CPU 4% 54°`, `GPU 13% 36°`, `RAM 34%`, each with a
thin bar underneath in the theme's accent that fills with load, turning to the warning colour
(CPU 70 %, GPU 80 %, RAM 80 %) and the danger colour (85 / 95 / 90 %); temperatures turn
amber/red from 80/90 °C (CPU) and 90/100 °C (GPU junction). The CPU and GPU widgets gained a
temperature sensor (2 s, stopped in game mode), so the separate temperature dial
(`org.workshop.coolant`) left the bar; it's still available on the desktop. Clicking a readout
still opens its full gauge. Checked on Lightning, Mist and Crimson.

## Readout cards instead of the dial popups (2026-11-28)
Clicking a bar readout opened the old dial gauges. Each now opens a card in the same style
(`plasmoids/shared/VitalsCard.qml`): the label and part name (CPU model from /proc/cpuinfo, GPU
model), the value large in the monospace font with the temperature beside it, a one-minute
history graph in the accent (amber/red past the warning line, which is drawn dashed), and
detail tiles:
- CPU: hottest and average temperature, clock and peak clock, user/system load, threads.
- GPU: junction and edge temperature, VRAM, power (PPT), core clock, fan.
- RAM: applications, cache, free, swap.
The history is sampled with the readout (1 s, RAM 2 s; not in game mode); the extra detail
sensors only run while the card is open. The dial (`Dial.qml`) is kept for the desktop
temperature gauge.

## Audit (2026-11-28, evening)
- **Removed**: the temperature dial widget (`org.workshop.coolant`; its readings are in the CPU
  and GPU readouts), `Dial.qml` and `CompactGauge.qml` (only it used them), two unused constants
  (`workshop-bar.py` PRESETS, `workshop-settings.py` LIVE), a stale property in the RAM widget
  and an unused function in the log-out screen. `workshop-plasmoids.sh` now uninstalls Workshop
  widgets that are no longer in the repo, so older installs match.
- **Fixed**: the Alt+Tab switcher's title row had the id `header`, which the grid's own `header`
  property shadowed; the snap layouts overlay kept the colours of the theme the launcher started
  with (it now refreshes them when it opens).
- **Safer after Plasma updates**: if an update changes Plasma's lock screen, log-out screen or
  OSD, the login health check switches that screen back to Plasma's own (removing the Workshop
  copy, which falls back by itself) and says so, instead of risking a lock screen that won't
  show. Checked that the lock screen falls back cleanly; covered by a test.
- **Lighter**: snap layouts only listen to pointer movement while a window is being dragged.
- Measured: plasmashell about 2.6 % of one core, KWin about 6 % (with a video playing and an
  animated wallpaper showing), the launcher idle. Logs show no Workshop warnings (the remaining
  ones are Panel Colorizer's and Plasma's own).

## Right pill: theme, wallpapers, quick panel, tray (2026-11-28)
- The quick panel's button is now a toggle-switches icon (`wi-controls`: one switch on, one
  off) instead of a mouse, since the panel is quick controls; the wireless mouse's battery level
  stays beside it as a small bar (green, amber under 30 %, red under 15 %). XP uses a full-colour
  settings icon.
- The right pill is exactly: theme switcher, wallpaper switcher, quick panel, then the tray,
  which shows only its ⌄ arrow; volume, network and every app icon are inside it. The two
  switchers are now on the bar on their own (fixed at the tray's icon width) rather than inside
  the tray. XP keeps its classic notification area (switchers and volume in the tray). The tray
  lists are per layout (`TRAYS` in `workshop-bar.py`).
- Restarting Plasma now clears systemd's start limit first: several restarts close together
  (an install, a switch to or from XP) could otherwise leave Plasma stopped.

## Tighter pills; clickable warning card (2026-11-28)
- Right pill: the theme, wallpaper and quick panel buttons are narrower (1.35 × the icon size,
  was 1.7), so the four sit closer together.
- Monitoring pill: the readouts keep their spacing on the right (1 px left, 8 px right), and a
  self-hiding widget at an island's edge next to a fixed one (the warning lamps before CPU) now
  pads only its outer side: the lamp sits about 10 px from CPU instead of 20+. Lamps are a little
  smaller and closer together.
- Warning card: one tile per lamp; **Updates** opens the CachyOS updater (`cachy-update`) and
  **Failed units** opens `workshop-failed-units` (new: each failed system/user unit with its
  status and last log lines, and how to restart, read the log or clear the list), both in a
  terminal opened by the launcher (`runInTerminal` on its D-Bus interface), so they are normal
  windows outside plasmashell. Opening the card re-reads the failed units; after an action the
  lamps re-check two minutes later. Checked with a deliberately failed test unit (since cleared)
  and by opening the updater (closed at its prompt; nothing was updated).
- Fix (same evening): with the narrower button the mouse battery bar ran into the tray. The
  quick panel button now lays out the icon and the bar as one centred row and is as wide as both
  plus the same side padding as its neighbours.

## Fix: Plasma crashed from the warning card (2026-11-28)
Opening or clicking the warning card could crash plasmashell (three crash reports, all while the
card's popup was being sized). Two causes, both fixed in `org.workshop.warninglights`:
- The widget's "hidden when all clear" status was bound to `expanded`, so closing the card
  (from inside a tile's own click) could hide the widget while Plasma was still laying it out.
  The status now follows a `pinned` flag that stays set while the card is open and for 0.8 s
  after; the card closes just after the click is handled (`Qt.callLater`).
- The card's tiles and the bar's lamps came from a list rebuilt with every sensor reading
  (every 2 s), so Plasma recreated them while sizing the popup. They are now a fixed set of four
  that update in place (only lit lamps show on the bar).
Checked: a dozen open/close cycles and four tile clicks (Details three times, Update once) with
no crash; a test guards both causes.

## Fix: updates lamp stayed lit; gap on the other bar (2026-11-29)
- After updating, the UPD lamp stayed lit: only the bar whose Update tile was clicked
  re-checked, once, two minutes later. Each bar now watches `/var/log/pacman.log` with a sleeping
  inotify watcher (`workshop-wait-change`, no polling); pacman closes the log when it finishes,
  whoever ran it, and three seconds later every bar re-checks updates and failed units.
- When its lamps went out the warning widget left an empty gap at the start of the monitoring
  pill (the island edge padding stayed on the hidden widget). The lamps now pad their own left
  side, only while lit, and take no island padding (`kind()` in `workshop-bar.py` returns none
  for a self-hiding widget at an island's edge next to a fixed one); the CPU readout carries the
  pill's edge.
- Follow-up: the pill's rounded left end still went missing after a lamp went out (seen by
  opening the card while a warning cleared). Panel Colorizer rounds the end on the pill's first
  widget and loses track when a widget hides or is (almost) empty. The warning lamps now never
  hide: they are always the pill's first widget, a few px wide when nothing is lit (under that,
  Colorizer skips them), with the island's start padding; the plain-hiding status is gone
  entirely. Failed units are re-checked every minute (was 5), so both bars agree quickly.

## Finish pass: smooth theme switch, audit, bugs (2026-11-29)
- **Theme switch**: behind a veil drawn by the launcher (`scripts/workshop-veil.qml`): a softly
  blurred picture of the new theme's wallpaper fades in on every screen (280 ms), the whole
  switch happens underneath, and the veil fades out (520 ms) once plasmashell's CPU has calmed
  (two 100 ms samples under a fifth of a core). The veil runs in the launcher's own process, so
  it keeps animating while plasmashell is busy; nothing restyles in steps on screen. About 2 s
  per switch (to/from XP ~9 s, covering the bar rebuild and Plasma restart). `--instant` skips
  it; without the launcher the switch is direct. The old screenshot cover (`workshop-fade.qml`,
  which froze the desktop) is gone. The veil lifts itself after 15 s whatever happens.
- **Layer-shell surfaces on the right screen**: the veil and the snap-layouts overlay were placed
  by QML's screen wrapper, which layer-shell ignores, so they could land on one screen. The
  launcher now hands QML the real `QScreen` objects (`backend.screens`).
- **Less polling**: the theme switcher no longer starts a Python process every minute on each
  bar (it reads at start and when its popup opens); widgets no longer re-read the palette every
  10 minutes (they read at start, then follow the colour scheme).
- **Memory**: the veil's windows (about 65 MiB of buffers) exist only during a switch and the
  launcher trims freed memory afterwards (idle ~145 MiB, ~180 MiB after a switch, was 210).
- **Bugs**: the desktop clock card could stay a minute behind (a fixed 60 s timer that Qt may
  fire early; it now re-aims at each next minute); the snap strip closes itself if KWin's drag
  reports stop arriving; removed an unused import and an unused VRAM sensor.
- **Checked**: every theme in turn (bar recolours each time), to XP and back, the wallpaper and
  theme popups after each switch (the wallpaper switcher not opening was from when it lived in
  the tray), picking wallpapers, launcher, clipboard, snap layouts, quick panel, game mode on/off,
  health check, logs. The red SYS lamp is real: `openrazer-daemon` fails because the user isn't
  in the `openrazer` group.

## Fix: login-screen sync gave up after many quick theme switches (2026-11-29)
- A theme switch writes the files the login-screen sync watches several times; many switches in
  a row hit systemd's default start limit (5 starts in 10 s), which left
  `workshop-login-sync.service` failed and its path unit no longer watching (the login screen
  stopped following the theme). The service now has no start limit and waits 3 s first so a
  burst of writes becomes one sync; the path unit has no trigger limit; `--auto` clears an old
  failure. Needs `sudo scripts/workshop-login-sync.sh --auto` once to install the new units.
- The health check now reports any failed `workshop-*` service, with its fix.
- `workshop-failed-units`: R refreshes, C clears the list (system units ask for your password),
  Q quits; Workshop's own units show the exact fix.



## Fix: a theme switch while gaming left one screen on the old wallpaper (2026-11-29)
Switching from Amethyst to Crimson during a game set the wallpaper on only one screen
("set ... on 1 screen(s)"): the other monitor was off or asleep, so Plasma listed no desktop for
it, and wallpapers were written only to desktops on a screen. Now:
- wallpaper writes go to every desktop Plasma has (`desktops()`), on a screen or not; off-screen
  desktops also drop per-desktop pictures, which belonged to the old theme;
- when a screen comes back (powered on, woken, re-plugged) the launcher re-applies the current
  theme's wallpapers four seconds later (`workshop-wallpaper theme`, new);
- the "which pictures does this theme show" logic lives in one place
  (`workshop-wallpaper.theme_pictures` / `apply_theme`), used by theme switches, the veil and
  returning screens.

## Command palette, storage and updates cards, self-repair (2026-11-29)
- **Launcher command palette** (`workshop-launcher.py`): `:word` finds emoji (Enter copies);
  `?words` searches the web (DuckDuckGo); "5 km in mi", "70 f to c", "2 gib to mb",
  "100 kmh in mph" convert units, and "20 usd in gbp" converts currency with daily ECB rates
  (frankfurter.app, cached 12 h in `~/.cache/workshop/rates.json`, fetched in the background;
  the result appears when they arrive). Quick actions match what you type and show above the
  apps: lock, sleep, restart/shut down (through the confirmation card), log out, night light,
  Do not disturb, game mode, mute the mic, screenshot, empty the trash, failed services,
  update, and every theme.
- **Storage and Updates pages** in the warning card (`workshop-storage`, new): Storage shows
  disk use, then the package cache, system logs, unused packages, unused Flatpak runtimes, the
  AUR build cache, the trash and app caches, each with its clean-up (run in a terminal, so
  anything that needs your password asks there); Updates lists pending repo and AUR updates
  with Update now. Measured only when a page opens; the popup follows each page's height.
- **Self-repair** (`workshop-check --repair`, and at every login): re-applies the widget
  performance patches after their packages update, re-installs missing Workshop widgets,
  re-links missing tools (the list now comes from install-cli.sh), refreshes the window-corner
  shaders after the effect updates, and (re)starts the launcher and its KWin scripts; then a
  notification says what it repaired. Packages and KWin effects still need you (password,
  rebuild); the restyled screens still fall back to Plasma's own until re-installed.

## Theme maker and two new themes, device batteries, backup and restore (2026-11-29)
- **Theme maker** (`workshop-theme-maker <name> --from <folder or pictures>`): reads small copies
  of the pictures, groups vivid pixels into hue families (a slice of 15° plus its neighbours,
  weighted by saturation and brightness), takes the strongest family as the accent and the
  strongest at least 60° away as the second colour, tints the dark field with the hue of the
  picture's dark areas, lightens accents until they reach 4.5:1 contrast on the window colour,
  matches the Tela icon colour and the animated effect (warm: embers, blue: stars, else
  fireflies), and writes a theme in the shape of the built-in ones; the pictures are copied to
  `~/Pictures/Wallpapers/<name>`. Checked against Amethyst's wallpapers: it lands near the
  hand-made magenta.
- **Solar** and **Aurora**, made with it from two wallpapers in `~/Pictures/Wallpaper`.
- **Themes are found, not listed**: `workshop-theme list --json` returns every theme file (with
  a `swatch` and an `order`); the theme switcher, the quick panel, the wallpaper tool and the
  tests read it, so a new theme appears everywhere by itself.
- **Device batteries** (`workshop-batteries`, new): MouseForge (the mouse), UPower (Bluetooth or
  USB headsets, controllers, keyboards, mice, pens) and KDE Connect (phones and tablets, only if
  it is already running); the quick panel lists them with level bars, its button shows the
  lowest, and the tooltip lists them all.
- **Backup and restore** (`workshop-backup save|show|restore`, new): your choices (theme,
  day/night schedule, bar blur, animated wallpaper settings, launcher folder, game mode options,
  each theme's wallpaper picks), the launcher's most-used apps, your wallpaper folders and your
  themes, in one .tar.gz. Restoring keeps a copy of what it replaces, rewrites paths for a
  different home folder, adds wallpapers and themes you don't have, and applies the theme (and
  the day/night timer). `install.sh --restore FILE` does it as part of an install.


## Notification cards and music-reactive wallpaper (2026-11-29)
- **Notification popups** are Workshop cards, like the OSD and launcher: the theme's card
  colour with a faint edge instead of Plasma's frame, an accent stripe on the left that shrinks
  as the popup's time runs out (amber for critical ones), and the app icon in an accent disc.
  The notifications applet's QML is compiled into it (its module is registered from C++, so an
  import-path override can't reach it, unlike the OSD); the quick panel loads
  `NotificationStyler.qml`, which follows Plasma's popups as they're made and dresses each one.
  Actions, replies, progress and history stay Plasma's own; anything it can't find after a
  Plasma update simply stays Plasma's.
- **Wallpaper pulses with music** (Workshop Live, `MusicReact`, on by default; quick panel →
  Settings → "Pulse with music", or `workshop-settings liveMusic on|off`): while a media player
  is playing, the effect brightens and quickens on the beat. The level is Plasma's own audio
  peak meter on the speakers (no extra process), scaled to the song's recent loudest peak so it
  follows the music rather than the volume; it only runs while the effect does (not behind
  fullscreen or maximised windows), and the clock runs at 30 fps while it pulses.

## Kissa: a bracket-and-text theme (2026-11-29)
- **Kissa**, a theme that moves away from the pill look: earthy olive-brown and cream with sage,
  terracotta, slate, mauve and gold; Iosevka (JetBrains Mono until `ttc-iosevka` is installed);
  square-ish windows; the bar as `[ bracketed ]` islands; `CPU:12%`-style readouts in colour;
  numbered desktops; square notification cards; two generated wallpapers (dusk and night
  hills). See docs/themes.md.
- Theme engine: `fontFallback`/`monoFallback` (used when the theme's font isn't installed);
  `islands.sides` (edges only on an island's outer ends, wider); `widgets.style: "terminal"`
  and `widgets.labels` for the text readouts and numbered desktops.
- A switch that changes the typeface (to or from Kissa) restarts plasmashell under the veil
  first, before anything else talks to it: plasmashell keeps the font it started with, so the
  bar kept Kissa's monospace font after switching away. The veil stays up until the new
  plasmashell has settled.
- Fix: a theme whose remembered wallpaper was for one screen only left the other screen on the
  previous theme's picture. The other screens now get the theme's default first.
- **Look: Classic or Kissa on any theme** (theme switcher → Look, quick panel → Settings → Bar,
  `workshop-theme style theme|classic|kissa`, `workshop-settings style ...`): "Theme's own"
  keeps each theme's look; Classic gives every theme pills, dots, gauge bars, rounded windows
  and IBM Plex Sans; Kissa gives every theme `[ bracketed ]` islands, numbered desktops,
  `CPU:12%` text readouts (tags in the theme's own colours), square windows and Iosevka. Only
  shape and fonts change, never colours; XP keeps its own look. Changing the look re-applies
  the theme behind the veil and tells the styled widgets directly (the colours don't change, so
  they wouldn't notice otherwise). Saved in ~/.config/workshop/style (and in backups).

## Audit (2026-11-29)
- Unused code: none in the scripts (every top-level function and constant is used); the splash's
  unused `ink` property removed. No unreferenced files.
- Idle: plasmashell averages about 0.7 % of a core with music playing (visualizer and pulsing
  wallpaper); nothing polls; the debug logging used while building the notification cards is gone.
- A theme with a wallpaper picked for one screen loaded the theme's default there first and then
  the pick (two decodes of a large image): the default now skips screens that have their own.
- Changing the look while on XP no longer re-applies XP (it keeps its own look).
- The font check (`fc-list`) runs once per switch instead of once per theme loaded.
- `backups/`: only the newest 10 bar backups are kept (each rebuild added one and nothing trimmed them); other files there are left alone.

## Lock screen per screen, quick panel battery at login (2026-11-30)
- **Lock screen shows each screen's own desktop picture** (Goku left and Vegeta right on Solar and
  Aurora, say), not one picture everywhere. Plasma's lock screen has a single wallpaper setting
  for all screens, so a small lock-screen wallpaper, Workshop Lock (`org.workshop.lockwall`),
  picks each screen's picture by its position from a map that `workshop-wallpaper` rewrites
  whenever a desktop picture changes (a theme switch, the wallpaper picker, a screen coming
  back). Installed with the live wallpaper (`workshop-livewall.sh`); the health check looks for
  both.
- **Quick panel battery at login**: when the first read finds no device (the mouse's receiver
  and the other battery services can still be starting), it asks again every 15 s, up to 8
  times, instead of waiting 5 minutes; so the bar beside the icon shows on every screen.

## Fix: the login check lit the SYS lamp (2026-11-30)
- The login self-check ran while the day/night schedule was switching theme, saw popup
  animations switched off for a moment, and exited with an error: its autostart unit stayed
  "failed" (SYS lamp lit) though nothing was wrong a minute later. At login it now waits for a
  running theme switch, re-checks after 20 s before reporting anything, and reports by
  notification only (it no longer fails its unit).
- Failed units: every unit now shows its exact restart command and how to clear it once fixed;
  Workshop's autostart units (names escaped as `app-workshop\x2d...`) get their own fix lines.

## Warning lamps: always clickable (2026-11-30)
- With nothing lit, the lamps widget was 4 px wide: after closing its card it was nearly
  impossible to click again. It now shows one dim, unlit lamp (brighter on hover and while the
  card is open), so updates, storage and services are always one click away.

## Theme maker fixes, Forever theme (2026-11-30)
- `workshop-theme-maker` (and five other scripts) were not executable: "permission denied".
  Fixed, and a test checks every linked tool.
- The theme maker keeps pictures in their own folder when they are already one folder in
  ~/Pictures/Wallpapers (any capitalisation) instead of copying them to a second one; the
  wallpaper picker no longer creates an empty lower-case folder beside it.
- README: a worked example (dry run with preview, make, apply).
- **Forever**, made from `~/Pictures/Wallpapers/Forever`: gold accent, steel-blue second colour,
  dark red-brown windows, embers.

## Span one picture across both screens (2026-11-30)
- Wallpaper switcher → **Span** (shown with more than one screen), or `workshop-wallpaper span
  <picture>`: the picture covers the box around all screens (scaled to fill, centred, never
  stretched out of shape) and each screen shows the part where it sits. The parts are cut once
  into ~/.local/share/workshop/span and reused; the theme remembers the span (a later pick for
  one screen ends it), a theme switch or a screen coming back re-cuts it for the current layout,
  and the lock screen shows the parts too. The animated wallpaper's drift is off for spanned
  parts so they stay lined up at the seam.
- Fix: the wallpaper switcher and quick panel looked for the theme's folder in lower case, so
  the Forever theme (folder `Forever`) showed no pictures.
- Fix: the wallpaper switcher only cleared its spinner after a "set", so after a Span it kept
  spinning and ignored clicks. Any finished change clears it now, and a 30 s guard frees the
  picker if a change never reports back.
- Audit (busy states): the theme switcher and the quick panel get the same guard (90 s) so a
  theme switch that never reports back cannot leave them stuck; a test checks that every widget
  that waits on a command has one. Every command each widget runs has its result handled.
- **Monochromatic**, made with the theme maker from `~/Pictures/Wallpapers/monochromatic`.

## Quick panel: notification rows (2026-12-01)
- A notification row in the quick panel ran its app's default action and closed itself on any
  click, so a notice with no visible text (the Lodestone install notice) looked like empty space
  that vanished. Rows now always show a title (the summary, else the first line of the text, else
  the app's name) and only react to a click when they have an action to run.

## Quick panel: no empty slot beside the tray (2026-12-01)
- Plasma's notifications applet shows itself in the tray whenever a notification is unread (an
  empty slot between the quick menu and the tray arrow, which opened a notification when
  clicked). Notifications are now marked read as they arrive (they stay in the quick panel and
  history), so the bar shows only the theme switcher, the wallpaper switcher, the quick menu
  and the tray. The applet itself must stay enabled in the tray: Plasma shows notification
  popups (and the Workshop popup cards) through it.

## README: a tour of the desktop (2026-12-01)
- Screenshots of the launcher, quick menu and its settings, the system lamps (and their storage and updates pages), the theme and wallpaper switchers, the lock screen, a notification, the volume popup and the desktop card; and every theme (now fourteen, with Forever, Monochromatic and Portal). Taken on a hidden-windows desktop; the lock screen's name and track are blurred.

## Clipboard history and the README image (2026-12-01)
- Clipboard history (Meta+V) was empty: it is Plasma's clipboard applet (Klipper) in the tray,
  and that applet had been switched off, so nothing copied was recorded. Re-enabled; the bar's
  tray settings now always keep the clipboard and notifications applets enabled (hidden in the
  overflow), and the health check reports when Klipper isn't running.
- README: the Monochromatic screenshot is `monochromatic-theme.jpg` (a new name, so browsers and
  GitHub's image cache show the corrected picture).

## Stress test (2026-12-01)
Ran 87 theme and look switches (veiled, instant, three at once), 28 popup open/close cycles on both
bars, notification bursts (hostile text, critical, empty, 6000-character bodies), 4 Plasma
restarts, 120 launcher calls with bad input, every setting with good and bad values, the
wallpaper, backup, controls, game mode and theme-maker tools with odd input, and the test lock
screen. After every switch: theme file, palette style, both wallpapers, lock screen plugin, the
launcher, failed units. No failed switch; memory levels off (launcher about 294 MB, Plasma 800-850 MB
after bursts). Bugs found and fixed:
- **The launcher crashed** on a malformed snap-layouts message: PyQt aborts the process on an
  uncaught error inside a slot. Slot errors are now logged and the launcher keeps running, and
  `snap_info` ignores malformed input.
- **Two theme switches at once could interleave** (one theme's colours with another's wallpaper):
  switches now take a lock and run one at a time.
- **Panel Colorizer logged about 1,000 errors** ("widths of undefined"): our island borders lacked
  the `custom` block it reads even when custom sides are off.
- `workshop-controls`: `dnd maybe` turned Do Not Disturb **off** (and `night` / `monitor` guessed
  too); on/off values are strict now, `mic` needs `toggle`, and an unknown sink or source is an error.
- Backup restore wrote any file name found in an archive into the Workshop folder; it now takes
  only the files a backup holds (and safe theme names), and a missing or corrupt archive gives a
  clean message.
- Tracebacks on bad input replaced by clean messages: `workshop-settings barBlur abc`, a wrong
  look name, `workshop-theme blur abc`, a bad `--at` time, `workshop-wallpaper --screen abc` and
  `span` on a missing file, theme maker with a corrupt or non-picture file (skipped, and never
  copied into the theme's folder).

## Delete a theme (2026-12-02)
- A × on each theme tile (theme switcher and the quick panel's theme page; not on the theme in
  use) asks "Delete <theme>?" and then runs `workshop-theme delete <name> --yes`
  (`scripts/workshop-theme-delete.py`). It removes what only that theme owns: the theme file,
  generated colour schemes, Klassy preset, Konsole colours and profile, Ghostty theme, Plasma
  style, Panel Colorizer presets, its recoloured cursor theme, XP window decoration, linked
  fonts, the cut-up pieces of spanned pictures, what the wallpaper tool remembers, and its slot
  in the day/night schedule. Its wallpapers folder in ~/Pictures/Wallpapers goes to the Trash
  (recoverable; `--keep-pictures` leaves it). Anything another theme also uses (the same cursor
  theme, wallpapers folder, decoration or font, or the same generated name) is kept and listed.
  The theme in use and the last theme are refused; every target must sit inside Workshop's own
  folders. `--dry-run` / `--json` print the plan without deleting anything.

## File-transfer popups, Do Not Disturb (2026-12-04)
- Dolphin's transfer progress (and every other popup) was hidden because Do Not Disturb had been
  left switched on permanently: during the stress test an app was holding popups back, which
  `workshop-controls state` reported as Do Not Disturb being on, and restoring that "on" set it
  for good. `dnd` now means only your own switch; a new `held` says an app is holding popups, and
  the quick panel's tile reads "Popups held by an app" then. Game mode saves and restores your
  switch correctly for the same reason.

## The dock rises with the launcher (2026-12-05)
- Opening the launcher (Meta) raises the real dock on that screen, as if the pointer were at the
  edge, and lets it hide when the launcher closes. An invisible widget at the end of the dock
  (`org.workshop.dockpeek`) asks for attention while the launcher is open, which is how Plasma
  raises an auto-hidden panel: no second dock, no space reserved, no windows moved. The launcher
  stops 68 px above the bottom so the dock is clickable, and closes when you pick another app.
  (An earlier attempt drew a copy of the dock inside the launcher; it is gone.)

## Every drive in the warning lamps (2026-12-05)
- The lamps' tooltip, the DISK tile and the Storage page show each mounted drive by name (the
  system disk as "System", others by their folder, e.g. "mydrive"), not one combined figure.
  `workshop-storage disks` reads them (one per drive, boot partitions left out). The DISK lamp now
  lights when any fixed drive is over 90 % full; a full USB stick is listed but doesn't light it.

## GPU edge temperature, room for 100 % (2026-12-06)
- The GPU readout on the bar, the GPU card's headline and the TEMP lamp use the **edge** temperature
  (`gpu/gpu0/temperature`), the one GPUs are normally monitored by; the junction (`temp2`), which runs
  20-40 °C higher under load, is a tile in the GPU card, amber from 95 and red from 105 °C. Bar colours
  for the GPU turn amber at 80 and red at 90 °C; the TEMP lamp lights at 90 °C (CPU or GPU edge).
- The bar readouts (CPU, GPU, RAM) reserve room for "100%": at full load the number no longer runs
  left into its label.

## Notification centre (2026-12-07)
- Clicking a notification in the quick menu (or its notifications page) opens a **notification
  centre** that slides out of the right edge of that screen: every notification with its full title
  and text (selectable; links open), with Open / the app's actions, Copy, Dismiss and Clear all, in
  the theme's colours (square in the Kissa look). The clicked one is highlighted. Esc, ✕ or a click
  elsewhere closes it. (`NotificationCentre.qml`, in plasmashell where the history lives.)
- Quick-menu rows show "quotes" and the like properly instead of `&quot;`.
- Found while checking the latest notification: after the KWin 6.8.4 update, Better Blur DX and
  Rounded Corners no longer load until rebuilt
  (`paru -S --rebuild kwin-effects-better-blur-dx kwin-effect-rounded-corners-git`, then log out
  and in). The health check reports this.
- Fix: the notification centre always opened on the left monitor; it now opens on the monitor you
  click on.

## Update guard (2026-12-12)
- The Updates page warns when the pending updates include KWin (or Qt): "Better Blur and Rounded
  Corners were built for the current KWin and will stop loading until rebuilt".
- When an effect that is switched on stops loading (what a KWin update does to a third-party
  effect), the lamps card shows a notice on top with the exact rebuild command and a **Rebuild now**
  button (runs it in a terminal; it asks for your password), and the lamps tooltip says so. Checked
  once a minute with the failed-unit check. `workshop-storage effects` / `updates` print the data.

## Busiest apps in the CPU, GPU and RAM cards (2026-12-12)
- Each card lists the five apps using the most CPU, GPU (and VRAM) or memory, refreshed every 3 s
  while the card is open, with an **End** button that asks first ("End zen? Unsaved work is
  lost."). `workshop-procs top cpu|ram|gpu` does the measuring (all of an app's processes added up;
  memory is resident minus shared; GPU from the kernel's per-process DRM counters), `workshop-procs
  end <name>` asks an app to quit. Plasma, KWin, the session and audio have no End button and the
  tool refuses them.

## Keep awake and focus sessions (2026-12-12)
- Quick menu: **Keep awake** (no screen dimming, lock or sleep until you turn it off:
  `workshop-awake on [MIN]|off`, a user unit holding Plasma's power-management and screensaver
  inhibitions) and **Focus** (a session of Do Not Disturb with a countdown on the tile, then a
  notification: `workshop-focus start|stop|status|length`; Do Not Disturb is put back as it was).
  The session length (15/25/45/60 min) is in Workshop settings → Focus. Both run as units, so they
  survive a Plasma restart. `workshop-controls awake|focus on|off` drive them from the panel.

## Notification centre extras (2026-12-12)
- A search box filters the list by app, title or text. **Mute app** on a notification stops that
  app's popups and history (undo in System Settings → Notifications). **Meta+N** opens the centre
  on the screen you're using (the shortcut is the Pit Board widget's own global shortcut, set on
  one bar; change it in System Settings → Shortcuts).

## Cheat sheet, launcher timers/kill, quick notes (2026-12-12)
- **Meta+/** shows every keyboard shortcut that is set (Workshop's first, then KWin, Plasma and the
  rest), searchable; `workshop-launcher keys` does the same. It reads what you've actually set.
- Launcher: `timer 10m tea` (also `remind me 2h call`) starts a notification timer that outlives
  the launcher; `kill zen` lists matching running apps to end (Plasma, KWin and the session are
  never offered); `note buy milk` adds a dated line to Documents/Quick notes.md, and `notes` opens it.
  The quick note is a text file rather than a card, so any editor or sync tool can use it.

## Snapshots on the Updates page (2026-12-12)
- The lamps card's Updates page shows the three newest btrfs snapshots (`workshop-snapshots list`).
  snapper needs to let your user in first; until it does the page shows an **Allow** button that
  runs the one command (`sudo snapper -c root set-config ALLOW_USERS=<you> SYNC_ACL=yes`) in a terminal.
- No separate "snapshot before Update now": CachyOS's snap-pac already takes one before and after
  every pacman update. `workshop-snapshots create "text"` takes one by hand.

## Hot corners (2026-12-12)
- Push the pointer into a screen corner to run an action: Overview, Show desktop, Launcher,
  Clipboard, Shortcuts or Lock screen. All four corners start as "Nothing". Set them in the quick
  panel's Settings (Hot corners), or `workshop-settings cornerTL|TR|BL|BR <action>`. A KWin script
  watches the corners and the launcher decides what happens; they're off while game mode is on.

## Sunrise and sunset theme switching (2026-12-12)
- `workshop-theme auto on --sun LAT LON` makes the day/night schedule follow the sun at that
  place (checked every 10 minutes, so it tracks the seasons); `--no-sun` goes back to fixed
  times. The coordinates are yours to give: the desktop never looks up your location.

## Workshop doctor (2026-12-12)
- `workshop-doctor` writes Documents/workshop-doctor.txt for a bug report: versions (Workshop,
  Plasma, KWin, Qt, kernel), the health check, KWin effects, failed services, recent Plasma and
  KWin errors and the Workshop settings. Your user name, host name, home folder, e-mail, IP and
  MAC addresses are blanked automatically; read the file before you share it.

## Scenes (2026-12-12)
- `workshop-scenes save work` remembers the open windows (app, desktop, position and size);
  `restore work` starts the apps that aren't running and puts every window back (a KWin script
  watches for a minute for slow starters). Nothing is closed. In the launcher: `scene` lists them,
  `scene save work` saves one. Scenes are plain JSON in ~/.config/workshop/scenes/.

## Smaller extras (2026-12-12)
- **Screen brightness:** one slider per screen in the quick menu, monitors included (Plasma's
  own brightness service, so no sudo): `workshop-controls brightness display0 70`.
- **Per-game game mode:** each Steam game game mode has seen is listed in the quick panel's
  Settings (Games) with its own way: Game mode, Keep gauges (readouts stay visible) or Leave
  alone (game mode stays off for it). `workshop-gamemode games | game ID default|gauges|skip`.
- **Wallpaper of the day:** `workshop-potd` fetches Wikimedia Commons' picture of the day, builds
  a "Picture of the day" theme from its colours and applies it; the Settings switch (or
  `workshop-potd on [HH:MM]`) does it every morning. Only Wikimedia is contacted.

## Launcher hover and pill-only popups (2026-12-21)
- The launcher, clipboard card, shortcut sheet and XP start menu no longer select the row under a
  pointer that was already there when they opened; the highlight follows the mouse only once it moves.
- On-screen popups (volume, brightness, MouseForge profile changes) are a pill with nothing behind
  it. Newer Plasma uses a different frame type that the old code didn't find, and the blur behind
  the popup covered its whole window. The window's frame is now an invisible pill-shaped one
  (shell/osd/osd-pill.svg), so the window, its blur and its outline are a pill; the clipped drop
  shadow is gone.
- The popups' last faint rectangle was Plasma's own drop shadow, which is drawn round the whole window.
  The popup window is now exactly the pill's size with its frame edges switched off, so there is no
  shadow, and its frame is a pill image of exactly that width (made per width by workshop-shell.py), so
  the blur behind it is a true pill with no corners.

## Panel responsiveness
- Theme, wallpaper, Pit Board and warning lights now release completed command data.
  Pit Board loads settings and theme lists on demand, and unchanged theme lists keep their buttons.

## Tray defaults
- New application icons start in the tray popup on both screens. Later visibility choices are respected.
- Pass real lists to the running Plasma trays so adding an icon keeps the others in the popup. XP volume also stays in the popup.

## Pit Board opening
- Preload the main controls, build other pages on their first visit and refresh status after opening.
  Keep unchanged app buttons, battery rows and brightness sliders in place during refreshes.

## Theme and wallpaper pickers
- Cache theme and screen data before either picker opens. Refresh
  in the background with one read per picker. Rapid openings share pending work.

## Desktop search
- Typing on the desktop starts a Workshop search in the normal or XP launcher. KRunner stays available.
