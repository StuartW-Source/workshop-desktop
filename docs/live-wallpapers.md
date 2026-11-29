# Live wallpapers (2026-11-27)

`wallpapers/org.workshop.livewall` is a Plasma wallpaper plugin ("Workshop Live"). One fragment
shader (`contents/ui/shaders/wall.frag`, compiled with `qsb` by `scripts/workshop-livewall.sh`)
draws the image cover-fitted and adds, in a single pass:
- **Drift:** 4 % zoom with a slow elliptical pan (never shows an edge).
- **Effect per theme** (`"live"` in the theme JSON: effect, tint, intensity): sweep (Graphite),
  haze (Mist), stars that twinkle only in dark areas (Midnight), rising embers (Crimson),
  wandering fireflies (Forest).

## Cost and pausing
- The clock is a Timer capped at 20 fps (`Fps`); nothing redraws while paused. About 0.5 % of a core in plasmashell while animating.
- A TaskManager model filtered to the wallpaper's screen pauses everything while a fullscreen
  window is there (and a maximised one, `PauseOnMaximized`, default on: the wallpaper can't be
  seen then anyway). Verified: under a transparent fullscreen window the frame difference on that
  screen drops from 0.9 to 0.02 (noise), and animation resumes when it closes.

## Use
`workshop-wallpaper set`, the wallpaper picker and `workshop-theme` all use Workshop Live
when it's installed and switched on; `workshop-wallpaper live off|on` switches every screen to
the plain image plugin and back, keeping the images.

(A stepped "cape in the wind" animation for the Forest wallpaper was tried and removed.)

## Per-desktop wallpapers (2026-11-28)
Plasma has one wallpaper per screen, not per virtual desktop, so Workshop Live does it itself:
`DesktopImages` (JSON list of image URLs by desktop position, "" = use `Image`) and
`TaskManager.VirtualDesktopInfo` pick the image for the current desktop. Two layers: the new
image loads in the back layer and fades in over 450 ms, then the old one is unloaded (only one
image is kept decoded). `workshop-wallpaper set <img> --desktop N|current` writes it (switching
a screen to Workshop Live if it was on the plain image plugin); a normal `set` changes only the
shared image and keeps per-desktop picks. Each theme remembers its picks
(`theme-wallpapers.json`, key `desktops`); a theme switch applies that theme's picks or clears
them. Tested with a temporary second desktop: cross-fade on switch both ways.

## Music (2026-11-29)
`MusicReact` (default on): `MusicPulse.qml` reads Plasma's audio peak meter (`VolumeMonitor` on
`PreferredDevice.sink`) while an MPRIS player is Playing. main.qml turns it into `beat` (0..1):
the peak over the recent loudest peak (which decays 0.5 % per frame, floor 0.04), only the part
above 40 % counts, quick rise and a soft fall. The shader multiplies the effect strength by
1 + 1.6 × beat and the clock runs up to 1.9× faster on the beat. Loaded only while the effect
runs, so nothing is measured while paused.
