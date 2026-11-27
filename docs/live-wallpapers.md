# Live wallpapers (2026-11-27)

`wallpapers/org.workshop.livewall` is a Plasma wallpaper plugin ("Workshop Live"). One fragment
shader (`contents/ui/shaders/wall.frag`, compiled with `qsb` by `scripts/workshop-livewall.sh`)
draws the image cover-fitted and adds, in a single pass:
- **Drift:** 4 % zoom with a slow elliptical pan (never shows an edge).
- **Effect per theme** (`"live"` in the theme JSON: effect, tint, intensity): sweep (Graphite),
  haze (Mist), stars that twinkle only in dark areas (Midnight), rising embers (Crimson),
  wandering fireflies (Forest).
- **Cape:** per image in `presets/live-wallpapers.json` (`cape: [x, y, w, h, amp]` in image UV).
  A sideways ripple inside the box, strongest at the hem and the trailing (left) edge, fading out
  at the edges and just below the hem, so nothing tears and a held object on the right stays
  still. It advances in steps at 8 fps, like hand-drawn frames. The Forest wallpaper's cloak uses
  it.

## Cost and pausing
- The clock is a Timer capped at 30 fps (`Fps`), the cape at 8 fps (`CapeFps`); nothing redraws
  while paused. About 0.5 % of a core in plasmashell while animating.
- A TaskManager model filtered to the wallpaper's screen pauses everything while a fullscreen
  window is there (and a maximised one, `PauseOnMaximized`, default on: the wallpaper can't be
  seen then anyway). Verified: under a transparent fullscreen window the frame difference on that
  screen drops from 0.9 to 0.02 (noise), and animation resumes when it closes.

## Use
`workshop-wallpaper set`, the wallpaper picker and `workshop-theme` all use Workshop Live
when it's installed and switched on; `workshop-wallpaper live off|on` switches every screen to
the plain image plugin and back, keeping the images.
