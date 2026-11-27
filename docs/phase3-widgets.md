# Phase 3 — Custom widgets

## Style: carbon racing (default)
Carbon-fibre faces (`shared/carbon.png`, a 16 px twill tile made by `scripts/make-carbon-tile.py`,
masked on the GPU by `CarbonFace.qml`), gunmetal bezels, thin white italic numerals with the red
zone's numerals and ticks in red, an orange needle with a soft glow (a wider translucent copy,
cheaper than a blur), LED shift lights on the tachometer (50–95 %, flashing past the red line),
recessed LED warning lamps with custom dashboard symbols (`shared/lamp-*.svg`: coolant, fuel pump,
service spanner, check-engine), aluminium/titanium gears with anodised-orange accents. Bar readouts
use the colour scheme's text colour (`panelInk`) so they match the rest of the bar.
Other styles (`metal`, `neon`, `outline`) remain for the Phase 5 themes via `palette.json`.

## Structure
- `plasmoids/shared/`: shared QML, copied into each widget's `contents/ui/shared/` at install
  (`scripts/workshop-plasmoids.sh`; the copies are gitignored).
  - `WorkshopPalette.qml`: colours from the Plasma colour scheme (live), plus fixed instrument
    colours (needle #ff5a1f, danger #e5383b, warn #ffb000), all overridable in
    `~/.config/workshop/palette.json` (re-read every 60 s). Must stay `visible: true`:
    hidden items never receive Kirigami theme colours (they read as black).
  - `Dial.qml`: analogue dial. Ticks, labels, colour zones (QtQuick.Shapes CurveRenderer),
    optional second needle, warning light. Needles use a SpringAnimation, which only runs
    while the needle moves.
  - `CompactGauge.qml`: panel form. Mini dial plus a fixed-width readout; click for the full gauge.
- Each gauge is one plasmoid: compact in panels, full on the desktop.
- Gotcha: don't name the palette instance `pal` in a widget. `pal: pal` inside a Dial binds
  the Dial's own property to itself.

## Widgets
| Widget | Sensor (poll) | Notes |
|---|---|---|
| `org.workshop.tachometer` | `cpu/all/usage` (1 s) | 0–10 ×1000 r/min = 0–100 %, amber 70–85, red line 85, REV light |
| `org.workshop.coolant` | `cpu/all/maximumTemperature`, `gpu/gpu0/temp2` (2 s) | 30–110 °C, GPU junction on the thin needle, TEMP light at CPU ≥ 90 / GPU ≥ 100 |
| `org.workshop.fuel` | `disk/all/freePercent`, `disk/all/free` (30 s) | E–F = free space, FUEL light under 10 % free. No battery on this machine |

| `org.workshop.odometer` | `os/system/uptime` (10 s), `network/all/totalDownload/Upload` (2 s) | Rolling drums: uptime DDD HH MM; data since boot 0000.00 GiB. Drums roll only on change |
| `org.workshop.gearshift` | TaskManager VirtualDesktopInfo | H gate: desktop 1 = N, 2–6 = gears 1–5 (7th = 6). Knob goes to neutral, across, into gear (~320 ms). Click or scroll |
| `org.workshop.warninglights` | sensors plus `checkupdates` (30 min), failed units (60 s) | TEMP red, DISK amber (<10 % free), UPD amber (any pending), SYS red (failed system/user units) |
| `org.workshop.gearclock` | local time | Real gear train (H 72 t, M 40 t, idlers A/B/G, seconds wheel E 26 t + F). Rotations derived from tooth ratios so teeth mesh. One escapement-style tick per second, nothing in between |
| `org.workshop.character` | sensors plus pacman.log (60 s) | Moods: hot > busy (10 s avg ≥ 60 %) > updated (pacman transaction < 10 min ago) > idle. Sprite slots below; placeholder robot otherwise |

### Character sprite slots
Put your own art in `~/.local/share/workshop/character/`, named `idle`, `hot`, `busy`, `updated`
with a `.gif` (animated) or `.png` extension. Missing slots fall back to the placeholder robot.
Pixel art is drawn unsmoothed.

## Gotchas
- QML property names can't start with an upper-case letter (`R` fails to load).
- `state` is a built-in Item property; don't declare your own (character uses `mood`).
- Desktop placement: removing widgets is deferred, so remove in one evaluateScript call
  and add in another, or new widgets get pushed aside.
- Position things inside an item after it has a size (gear knob: re-place on width/height change).
- Get QML errors from plasmawindowed with `QT_FORCE_STDERR_LOGGING=1`.

## Placement
- Bar: gear shift replaces the dots; warning lights and the three mini dials replace the five pie
  charts (`workshop-bar.py`).
- Desktop DP-2 (`scripts/workshop-desktop-widgets.py`): gauge cluster, odometer, character, gear clock.
  The script finds the Plasma screen number for the connector.
- `org.workshop.desktopdots` is kept in the repo but no longer used.
