# Graphite and Mist (2026-11-27)

Garage and Neon Tokyo were replaced by two monochrome themes in a sleek, minimal, rounded style
that matches the launcher. Blueprint is unchanged. The old definitions are in
`presets/themes/retired/` and can be restored by moving them back.

## Look
- **Bar:** pills. No frosted band (`islands.panelBlur: false`, panel alpha 0): the islands sit
  directly on the wallpaper, radius 16 on a 40 px bar, faint hairline edge, soft shadow.
- **Windows:** Klassy with 14 px corners, small round buttons, no separator, title bar in the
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
