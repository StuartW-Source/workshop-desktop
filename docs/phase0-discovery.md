# Phase 0 — Discovery (2026-11-26)

## Versions
- Plasma 6.8.3, KDE Frameworks 6.32.0, Qt 6.12.0
- Wayland session, kernel 7.3.6-1-cachyos
- Look-and-feel: CachyOS-Nord

## Hardware
- CPU: AMD Ryzen 7 9800X3D (8C/16T)
- GPU: AMD Radeon RX 9070 / XT (Navi 48), `amdgpu`, Mesa 26.3.1, RADV
- No battery (desktop) -> fuel gauge = disk only
- Monitors: 2x 2560x1440 @ 143.91 Hz, scale 1.0, VRR auto
  - DP-1 at x=2560 (primary, priority 1); DP-2 at x=0 (priority 2)

## Sensor IDs for widgets (org.kde.ksysguard.sensors)
| Use | Sensor ID | Note |
|---|---|---|
| CPU load (tacho) | `cpu/all/usage` | |
| CPU temp | `cpu/all/maximumTemperature` | k10temp Tctl, ~42 °C idle |
| GPU temp | `gpu/gpu0/temperature` (edge), `gpu/gpu0/temp2` (junction) | |
| GPU load/power/fan | `gpu/gpu0/usage`, `gpu/gpu0/power`, `gpu/gpu0/fan1` | |
| Disk | `disk/all/usedPercent`, `disk/all/freePercent` | |
| Uptime | `os/system/uptime` | seconds |
| Network totals | `network/all/totalDownload`, `network/all/totalUpload` | since boot |
| Memory | `memory/physical/usedPercent` | |
| Case fan | `lmsensors/nct6799-isa-0290/fan2` | only spinning nct fan (~650 RPM) |

lm_sensors: k10temp (Tctl/Tccd1), amdgpu (edge/junction/mem, fan1, PPT), nct6799 (many unlabelled/bogus
readings, e.g. AUXTIN3 -62 °C — ignore), 2x NVMe, 2x DDR5 SPD, MT7921 Wi-Fi.
No helper scripts needed for sensors. Helpers needed only for: `checkupdates`, failed systemd units.

## Current panels (both floating, bottom, 38 px)
- Panel 23 (screen 0) and Panel 134 (screen 1), identical:
  kickoff, pager, icontasks, margins separator, system tray, 5x systemmonitor, digital clock, show desktop.
- Desktops: folder view per screen.
- KWin: blur disabled; cube effect available (built-in, Plasma 6), wobbly built-in.

## Packages
| Package | Status |
|---|---|
| konsave | AUR 2.3.0 (not installed) |
| plasma6-applets-panel-colorizer | AUR |
| plasma6-applets-kurve-git | AUR (pulls in `cava`) |
| klassy | AUR |
| kando-bin | AUR |
| kwin-effects-better-blur-dx | AUR 2.6.0 (Wayland) |
| plasma6-wallpapers-wallpaper-engine-git | AUR (optional; not installed) |
| spectacle, python-pyaml | installed |
