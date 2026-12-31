#!/usr/bin/env python3
"""Check that every part of the Workshop desktop is installed and working.

    workshop-check                     report (exit 1 if something needs attention)
    workshop-check --json              the same as JSON
    workshop-check --repair            fix what it can first, then report
    workshop-check --notify [--delay N]  at login: repair, then a notification only if it repaired
                                       something or something still needs you
    workshop-check --install-autostart   run --notify at every login (installed by install.sh)

Repairs by itself (after Plasma or package updates): the widget performance patches, missing
Workshop widgets or tools, the window-corner shaders, the launcher and its KWin scripts. Only
reported (they need your password or a rebuild): packages and KWin effects. The restyled
screens (OSD, lock, log-out) fall back to Plasma's own until re-installed.

Checks: packages, KWin effects actually loading (Better Blur DX and rounded corners must be
rebuilt after a Plasma update, or KWin silently refuses them), Workshop widgets and the live
wallpaper plugin, the patched third-party widgets (re-patch after their packages update), the
launcher, the command-line tools, and the current theme's cursor set.
"""
import json
import re
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
STATE = HOME / ".config" / "workshop" / "check-state.json"
AUTOSTART = HOME / ".config" / "autostart" / "workshop-check.desktop"
LOCAL_PLASMOIDS = HOME / ".local" / "share" / "plasma" / "plasmoids"

REPO_PKGS = ["python-pyqt6", "python-dbus", "python-gobject", "python-pillow", "python-numpy", "ttf-ibm-plex",
             "ttf-jetbrains-mono", "spectacle", "layer-shell-qt", "qt6-shadertools", "qt6-declarative",
             "nodejs", "pacman-contrib", "cava", "power-profiles-daemon", "gamemode"]
AUR_PKGS = ["plasma6-applets-panel-colorizer", "plasma6-applets-kurve-git", "plasma6-applets-window-title",
            "kwin-effects-better-blur-dx", "kwin-effect-rounded-corners-git", "klassy", "kando-bin",
            "konsave", "tela-circle-icon-theme-git", "bibata-cursor-theme-bin"]
# KWin effect id -> (what it is, how to fix it when it won't load)
EFFECTS = {
    "better_blur_dx": ("bar and popup blur", "rebuild it for this Plasma: paru -S --rebuild kwin-effects-better-blur-dx (then log out and in)"),
    "workshoppopups": ("popup animations", f"re-run {SCRIPTS}/workshop-kwin.sh"),
    "kwin4_effect_shapecorners": ("rounded window corners",
                                  "rebuild it for this Plasma: paru -S --rebuild kwin-effect-rounded-corners-git (then log out and in)"),
}
PATCHED = {"luisbocanegra.audio.visualizer": "audio visualizer",
           "luisbocanegra.panel.colorizer": "Panel Colorizer"}
# every tool install-cli.sh links (read from it, so the two never disagree)
TOOLS = (re.search(r"for tool in ([^;]+); do", (SCRIPTS / "install-cli.sh").read_text()) or [None, ""])[1].split() \
    or ["workshop-theme", "workshop-wallpaper", "workshop-launcher", "workshop-check"]


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired) as e:
        return subprocess.CompletedProcess(cmd, 1, "", str(e))


def kread(file, group, key):
    return run("kreadconfig6", "--file", file, "--group", group, "--key", key).stdout.strip()


def version_of(meta):
    try:
        return json.loads(meta.read_text()).get("KPlugin", {}).get("Version", "")
    except (OSError, ValueError):
        return ""


def checks(heal=False):
    """[(ok, area, message, fix)]. heal: if a Plasma update changed a screen Workshop restyles,
    switch it back to Plasma's own (so e.g. locking keeps working) and say so."""
    out = []
    add = lambda ok, area, msg, fix="": out.append((ok, area, msg, fix))

    # packages
    missing = [p for p in REPO_PKGS + AUR_PKGS if run("pacman", "-Q", p).returncode != 0]
    add(not missing, "packages", "all installed" if not missing else "missing: " + " ".join(missing),
        "run ./install.sh (it asks before installing)")

    # KWin effects: configured on, but is KWin actually running them?
    if run("qdbus6", "org.kde.KWin", "/Effects").returncode == 0:
        theme_now = (HOME / ".config/workshop/theme").read_text().strip() if (HOME / ".config/workshop/theme").exists() else ""
        for fx, (what, fix) in EFFECTS.items():
            if fx == "kwin4_effect_shapecorners" and theme_now == "xp":
                continue   # XP draws its own corners
            if kread("kwinrc", "Plugins", f"{fx}Enabled") != "true":
                add(False, "effects", f"{what} ({fx}) is switched off", f"re-run {SCRIPTS}/workshop-kwin.sh")
                continue
            loaded = run("qdbus6", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects.isEffectLoaded", fx)
            ok = loaded.stdout.strip() == "true"
            add(ok, "effects", f"{what} loaded" if ok else f"{what} ({fx}) isn't loading", fix)
    else:
        add(False, "effects", "can't reach KWin (not a Plasma Wayland session?)")

    # Workshop widgets and the wallpaper plugin
    want = sorted(p.name for p in (REPO / "plasmoids").glob("org.workshop.*"))
    gone = [w for w in want if not (LOCAL_PLASMOIDS / w).is_dir()]
    add(not gone, "widgets", f"{len(want)} Workshop widgets installed" if not gone
        else "not installed: " + ", ".join(gone), f"run {SCRIPTS}/workshop-plasmoids.sh")
    lw = all((HOME / ".local/share/plasma/wallpapers" / p).is_dir() for p in ("org.workshop.livewall", "org.workshop.lockwall"))
    add(lw, "widgets", "wallpaper plugins installed (live, lock screen)" if lw else "a wallpaper plugin is missing",
        f"run {SCRIPTS}/workshop-livewall.sh")

    # patched copies of third-party widgets: stale once the package updates
    for pid, what in PATCHED.items():
        sysmeta = Path("/usr/share/plasma/plasmoids") / pid / "metadata.json"
        mine = LOCAL_PLASMOIDS / pid / "metadata.json"
        if not sysmeta.exists():
            continue
        if not mine.exists():
            add(False, "widgets", f"{what}: performance patch not applied", f"run {SCRIPTS}/workshop-patch-plugins.sh")
        elif version_of(sysmeta) != version_of(mine):
            add(False, "widgets", f"{what} updated ({version_of(mine)} -> {version_of(sysmeta)}); "
                "the patched copy is older", f"run {SCRIPTS}/workshop-patch-plugins.sh")
        else:
            add(True, "widgets", f"{what} patch up to date")

    # Alt+Tab switcher, OSD, log-out screen and splash (re-install after Plasma updates)
    switcher = kread("kwinrc", "TabBox", "LayoutName")
    sw_ok = switcher.startswith("org.workshop.switcher") and (HOME / ".local/share/kwin/tabbox" / switcher).is_dir()
    add(sw_ok, "shell", "Workshop window switcher in use" if sw_ok else f"window switcher is {switcher or 'the default'}",
        f"re-run {SCRIPTS}/workshop-kwin.sh")
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location("workshop_shell", SCRIPTS / "workshop-shell.py")
        shell = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(shell)
        back = shell.fall_back_if_stale() if heal else []
        if back:
            add(False, "shell", "Plasma was updated: back to Plasma's own " + ", ".join(back),
                f"re-run {SCRIPTS}/workshop-shell.py for the Workshop ones")
        shell_problems = shell.check()
    except Exception as e:   # noqa: BLE001 - a broken check must not hide the others
        shell_problems = [(f"can't check the OSD, lock and log-out screens and splash: {e}", "")]
    for msg, fix in shell_problems:
        add(False, "shell", msg, fix)
    if not shell_problems:
        add(True, "shell", "Workshop OSD, lock and log-out screens and splash installed")

    # Workshop's own services (system: the login-screen sync; user: auto theme...)
    failed = []
    for scope in ([], ["--user"]):
        listed = run("systemctl", *scope, "--failed", "--no-legend", "--plain").stdout
        failed += [l.split()[0] for l in listed.splitlines() if l.split() and l.split()[0].startswith("workshop-")]
    for unit in failed:
        fix = (f"sudo {SCRIPTS}/workshop-login-sync.sh --auto" if unit.startswith("workshop-login-sync")
               else f"re-run {REPO}/install.sh --no-packages")
        add(False, "services", f"{unit} failed", fix)
    if not failed:
        add(True, "services", "Workshop services running")

    # launcher (and its KWin scripts: snap layouts, game mode watcher) and tools
    up = run("qdbus6", "org.workshop.Launcher", "/Launcher").returncode == 0
    add(up, "launcher", "launcher running" if up else "launcher isn't running",
        "start it: workshop-launcher &  (or log out and in)")
    if up:
        snap = run("qdbus6", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting.isScriptLoaded",
                   "workshop-snap").stdout.strip() == "true"
        add(snap, "launcher", "snap layouts ready (Meta+Z)" if snap else "snap layouts script isn't loaded in KWin",
            "restart the launcher: pkill -f bin/workshop-launcher; workshop-launcher &")
    # clipboard history (Meta+V) is Plasma's clipboard applet (Klipper) living in the tray: with it
    # switched off nothing you copy is recorded
    klip = "org.kde.klipper" in run("qdbus6").stdout.split()
    add(klip, "launcher", "clipboard history running" if klip else "clipboard history isn't running (Klipper)",
        f"run {SCRIPTS}/workshop-bar.py --tray-fix, then restart Plasma: systemctl --user restart plasma-plasmashell")
    nolink = [t for t in TOOLS if not (HOME / ".local/bin" / t).exists()]
    add(not nolink, "tools", "command-line tools linked" if not nolink else "missing: " + " ".join(nolink),
        f"run {SCRIPTS}/install-cli.sh")

    # theme
    theme = (HOME / ".config/workshop/theme").read_text().strip() if (HOME / ".config/workshop/theme").exists() else ""
    if not theme:
        add(False, "theme", "no Workshop theme applied", "workshop-theme graphite")
    else:
        try:
            cursor = json.loads((REPO / "presets/themes" / f"{theme}.json").read_text())["cursor"]
        except (OSError, ValueError, KeyError):
            cursor = ""
        ok = not cursor.startswith("Workshop-Cursor-") or (HOME / ".icons" / cursor).is_dir()
        add(ok, "theme", f"{theme} applied" + ("" if ok else f", but cursor set {cursor} is missing"),
            f"python3 {SCRIPTS}/workshop-cursors.py {theme}")
    return out


# ---- self-repair (at login, --notify) ----------------------------------------------------------
def _load(name, file):
    import importlib.util
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def corners_stale():
    """The corner shaders are patched copies of the effect's: stale once the effect updates."""
    try:
        wc = _load("workshop_corners", "workshop-corners.py")
        if not all((wc.SYSTEM / n).exists() for n in wc.NAMES):
            return False
        want = wc.shortest_screen() - wc.MARGIN
        return any(not (wc.LOCAL / n).exists()
                   or (wc.LOCAL / n).read_text() != wc.patch((wc.SYSTEM / n).read_text(), want)
                   for n in wc.NAMES)
    except Exception:   # noqa: BLE001 - never let a repair check stop the others
        return False


def repair():
    """Fix what commonly breaks after a Plasma or package update, before reporting. Returns what
    was repaired. Things that need your password or a rebuild (packages, KWin effects) are only
    reported; the restyled screens fall back to Plasma's own instead (see checks(heal=True))."""
    fixed = []
    restart_shell = False
    # performance-patched copies of third-party widgets, older than their package now
    stale = []
    for pid in PATCHED:
        sysmeta = Path("/usr/share/plasma/plasmoids") / pid / "metadata.json"
        mine = LOCAL_PLASMOIDS / pid / "metadata.json"
        if sysmeta.exists() and (not mine.exists() or version_of(sysmeta) != version_of(mine)):
            stale.append(PATCHED[pid])
    if stale and run("bash", str(SCRIPTS / "workshop-patch-plugins.sh")).returncode == 0:
        fixed.append("re-applied the performance patches to " + " and ".join(stale))
        restart_shell = True
    # Workshop widgets
    want = sorted(p.name for p in (REPO / "plasmoids").glob("org.workshop.*"))
    if any(not (LOCAL_PLASMOIDS / w).is_dir() for w in want):
        if run("bash", str(SCRIPTS / "workshop-plasmoids.sh")).returncode == 0:
            fixed.append("re-installed the Workshop widgets")
            restart_shell = True
    # command-line tools
    if any(not (HOME / ".local/bin" / t).exists() for t in TOOLS):
        if run("bash", str(SCRIPTS / "install-cli.sh")).returncode == 0:
            fixed.append("re-linked the command-line tools")
    # window corner shaders (the rounded-corners effect was updated)
    if corners_stale() and run(sys.executable, str(SCRIPTS / "workshop-corners.py")).returncode == 0:
        for verb in ("unloadEffect", "loadEffect"):
            run("qdbus6", "org.kde.KWin", "/Effects", f"org.kde.kwin.Effects.{verb}", "kwin4_effect_shapecorners")
        fixed.append("updated the window-corner shaders for the new rounded-corners effect")
    # the launcher, and its KWin scripts (snap layouts, game mode watcher)
    launcher_up = run("qdbus6", "org.workshop.Launcher", "/Launcher").returncode == 0
    snap = run("qdbus6", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting.isScriptLoaded",
               "workshop-snap").stdout.strip() == "true"
    if not launcher_up or not snap:
        if launcher_up:
            run("pkill", "-f", r"^python3 .*workshop-launcher( |$)")
            time.sleep(0.5)
        run("systemd-run", "--user", "--collect", "--quiet", str(HOME / ".local/bin/workshop-launcher"))
        fixed.append("restarted the launcher" if launcher_up else "started the launcher")
    if restart_shell:   # load the re-installed widgets
        run("systemctl", "--user", "reset-failed", "plasma-plasmashell")
        run("systemctl", "--user", "restart", "plasma-plasmashell")
    return fixed


def plasma_version():
    r = run("plasmashell", "--version")
    return r.stdout.strip().split()[-1] if r.stdout.strip() else ""


def notify(problems, updated):
    """A themed Plasma notification listing what to fix; clicking it opens the full report."""
    title = (f"Plasma updated to {updated}: " if updated else "") + \
        ("1 thing needs attention" if len(problems) == 1 else f"{len(problems)} things need attention")
    body = "\n".join(f"• {m}" + (f"\n   {f}" if f else "") for _, _, m, f in problems[:4])
    run("notify-send", "--app-name=Workshop", "--icon=preferences-desktop-theme", title, body)


def wait_for_theme_switch(longest=90):
    """Wait while workshop-theme is applying a theme (it restyles everything for a few seconds)."""
    end = time.time() + longest
    while time.time() < end and run("pgrep", "-f", r"workshop-theme(\.py)? [a-z]").returncode == 0:
        time.sleep(2)


def install_autostart():
    AUTOSTART.parent.mkdir(parents=True, exist_ok=True)
    AUTOSTART.write_text(
        "[Desktop Entry]\nType=Application\nName=Workshop self-check\n"
        f"Exec={sys.executable} {Path(__file__).resolve()} --notify --delay 40\n"
        "NoDisplay=true\nX-KDE-StartupNotify=false\n")
    print(f"login self-check: {AUTOSTART}")


def main():
    a = sys.argv[1:]
    if "-h" in a or "--help" in a:
        sys.exit(__doc__)
    if "--install-autostart" in a:
        install_autostart()
        return
    if "--delay" in a:
        time.sleep(float(a[a.index("--delay") + 1]))   # let the session settle after login
    if "--notify" in a:
        wait_for_theme_switch()
    repaired = repair() if "--notify" in a or "--repair" in a else []
    if repaired:
        time.sleep(3)   # let a restarted launcher / plasmashell come up before checking
    results = checks(heal="--notify" in a)
    problems = [r for r in results if not r[0]]
    if problems and "--notify" in a:
        # a theme switch (the day/night schedule at login, say) or Plasma restarting can leave
        # something half-applied for a moment: only report what is still wrong a little later
        time.sleep(20)
        wait_for_theme_switch()
        results = checks(heal=True)
        problems = [r for r in results if not r[0]]
    if "--json" in a:
        print(json.dumps([{"ok": ok, "area": ar, "message": m, "fix": f} for ok, ar, m, f in results], indent=1))
    elif "--notify" in a:
        pv = plasma_version()
        try:
            state = json.loads(STATE.read_text())
        except (OSError, ValueError):
            state = {}
        updated = pv if state.get("plasma") and pv and state["plasma"] != pv else ""
        if repaired:
            run("notify-send", "--app-name=Workshop", "--icon=preferences-desktop-theme",
                (f"Plasma updated to {updated}: " if updated else "") + "Workshop repaired itself",
                "\n".join(f"• {m}" for m in repaired))
        if problems:
            notify(problems, updated)
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps({"plasma": pv, "checked": time.time(),
                                     "problems": [m for _, _, m, _ in problems]}) + "\n")
    else:
        for m in repaired:
            print(f"  ⟳ repaired  {m}")
        for ok, area, msg, fix in results:
            print(f"  {'✓' if ok else '✗'} {area:9} {msg}" + ("" if ok or not fix else f"\n              → {fix}"))
        print(f"\n{'All good.' if not problems else f'{len(problems)} to fix.'}")
    # at login the notification is the report: exiting 1 there would leave the autostart unit
    # "failed" (and the SYS lamp lit) even after the problem is fixed
    sys.exit(1 if problems and "--notify" not in a else 0)


if __name__ == "__main__":
    main()
