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
