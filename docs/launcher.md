# Launcher (2026-11-27)

Modelled on the reference: a framed dark card with a search field and a list of apps in a
monospace font, the selected row highlighted.

## How it works
- `scripts/workshop-launcher.py` stays resident (PyQt6; started at login from
  `~/.config/autostart`). It owns the D-Bus service `org.workshop.Launcher` (`/Launcher`,
  `toggle`, `reindex`). Staying resident makes it open instantly.
- Meta: in Plasma 6, Meta on its own is an ordinary kglobalaccel shortcut owned by plasmashell's
  "Activate Application Launcher" (KWin's `[ModifierOnlyShortcuts]` is not used for it). Setup
  clears that action and gives Meta (`0x01000022`) and Alt+F1 to a command shortcut,
  `workshop-launcher-toggle.desktop`, which calls `toggle` over D-Bus (or starts the launcher).
- Look: soft and minimal: a rounded card (radius 24) with a faint hairline and a soft shadow, a
  pill search field, rounded selection rows tinted with the theme accent.
- The window (`scripts/workshop-launcher.qml`) is a wlr-layer-shell overlay (LayerShellQt), full
  screen and transparent, with the card centred. It sits above panels, takes the keyboard while
  open, opens on the screen you're working on, and closes on a click outside the card.
- Apps: XDG `.desktop` files (user entries override system ones), skipping NoDisplay/Hidden,
  OnlyShowIn/NotShowIn and missing TryExec. The list is rebuilt when an applications folder
  changes.
- Folders: chips under the search field: Recent, All, then Internet, Development, Games,
  Graphics, Multimedia, Office, Education, System, Settings and Utilities (empty folders are
  hidden). Apps are filed by their first matching freedesktop main category; anything else
  goes in Utilities. Left/Right with an empty search field (or Ctrl+Left/Right) changes folder;
  typing searches within the chosen folder (Recent and All search everything).
- Each row shows what the app is (generic name, or its description), so unfamiliar names
  still make sense. The list scrolls past seven rows (Up/Down, PageUp/PageDown, mouse wheel).
- Search: name prefix, then word prefix, then substring, then generic name / keywords /
  categories / executable, then description, then all words of a multi-word query anywhere
  ("text editor", "photo"), then letters in order; plus a boost for apps you use.
- With an empty query it shows the apps you use most (usage halves in weight every 30 days
  unused), topped up with your browser, terminal, files, settings and editor.
- Open apps come forward: launching an app that already has a window (matched by its desktop
  file, executable or StartupWMClass against KWin's desktopFileName / resourceClass /
  resourceName) un-minimises its most recent window, switches to its desktop and focuses it,
  through a one-shot KWin script. With no window, the script calls back `launchNew` and the app
  starts. The quick panel's app tiles go through the same path (`workshop-launcher launch ID`).
- Launch: `gtk-launch <id>` through a detached shell. (`kstart --application` waited forever
  for a window, leaving a process behind per launch, and never opened Dolphin while its daemon
  ran.) Usage is saved in
  `~/.local/share/workshop/launcher-usage.json`.
- Colours follow the Plasma colour scheme (View background and text) and the Workshop accent
  from `palette.json`, so the card matches each theme. The font is the theme's monospace font.

## Setup / undo
`scripts/workshop-launcher-setup.py` links the CLI, adds the app entry and autostart, and binds
Meta. `--undo` puts Meta back on Plasma's launcher and removes the autostart.

## Not yet tested
Typing into the open launcher and launching an app (needs a real key press). Meta was tested
through kglobalaccel's invokeShortcut.

## Power confirmation
`scripts/workshop-power.qml`, loaded by the resident launcher next to the launcher window, so it
opens instantly. `workshop-launcher power shutdown|reboot` (the quick panel's Restart / Shut
down) shows a centred card over a soft dim: "Shut down PC?" / "Restart PC?", No (focused by
default, accent ring) and Yes (theme warning colour). No timers. Esc, N or a click outside
cancels; Y, or Enter/Space on Yes, confirms. Confirming calls KDE's `logoutAndShutdown` /
`logoutAndReboot`, so apps are asked to close (and save) first. Colours follow the theme
(Plasma colour scheme + the Workshop palette's danger colour). `--test` makes Yes only close
the card.
