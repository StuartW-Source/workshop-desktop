# Roadmap

Planned next (chosen 2026-11-28, from the suggestions list):

1. **Game mode** (done 2026-11-28, see docs/changelog.md): one toggle (Pit Board and Workshop settings) that switches the power profile
   to performance, pauses live wallpapers and blur, turns on Do Not Disturb and hides the bar
   gauges; turns itself off when the game closes (fullscreen Steam games detected).
2. **Mixer page in the Pit Board** (done 2026-11-28; Easy Effects isn't installed, so no presets): per-app volume sliders, input level meter, mic-monitor
   toggle; Easy Effects preset switching alongside.
3. **Snap layouts** (done 2026-11-28: Meta+Z, or drag a window to the top middle of the screen): a themed overlay of layouts
   (halves, thirds, quarters, 2+1); drop a window into a slot, then fill the others from a list
   of open windows.

Other ideas from the same list, not scheduled: scenes (saved app sets per desktop), launcher
command palette (emoji, web search, unit/currency, quick actions), local-AI answers in the
launcher, quick note card, Easy Effects presets on the media pill, device batteries, focus mode,
updates and storage/health cards in the Pit Board, more retro themes (98-style, Aqua-style),
(the lock screen, boot and login splashes, log-out screen, OSD and Alt+Tab switcher were done 2026-11-28), hot corners, export/import of the whole setup.


## Chosen 2026-12-12 (all of them, built roughly in this order)

Done items get a line in docs/changelog.md. [ ] = not started, [x] = done.

Recommended first:
- [x] 1. **Update guard**: the Updates card warns before an update that includes KWin ("your blur and
  rounded corners will need rebuilding"), and the card offers a one-click "Rebuild effects" once
  they stop loading after an update.
- [ ] 2. **Top apps in the CPU, GPU and RAM cards**, by use, each with an End button.
- [ ] 3. **Caffeine and focus**: "Keep awake" in the quick menu, and a focus timer (Do Not Disturb,
  quiet gauges, a gentle notification at the end).

Quick wins:
- [ ] 4. **Notification centre extras**: Mute this app, search, Meta+N to open it.
- [ ] 5. **Shortcut cheat sheet** (Meta+/).
- [ ] 6. **Launcher: timers and process kill** ("timer 10m", "kill zen").
- [ ] 7. **Quick note card**: a scratch pad opened from the launcher, saved as plain text.

Bigger:
- [ ] 8. **Snapshots card** (btrfs + snapper): last snapshot, one before "Update now", a short list.
- [ ] 9. **Scenes**: save a set of open apps per desktop and bring it back in one click.
- [ ] 10. **Hot corners**: screen corners that run actions.
- [ ] 11. **Sunrise and sunset theme switching** (by your location, not fixed times).
- [ ] 12. **Workshop doctor**: one command that gathers versions, health check results and recent
  errors (names and paths blanked) for a bug report.

Smaller extras to fold in: monitor brightness sliders for both screens, per-game settings for game
mode, a wallpaper of the day that also builds a matching theme.
