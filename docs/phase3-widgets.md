# Phase 3 — Custom widgets (in progress)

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

## Placement
- Bar: the three mini dials replace the five pie charts (`workshop-bar.py`).
- Desktop: cluster on DP-2 (`scripts/workshop-desktop-widgets.py`, which finds the Plasma screen
  number for the connector).
