#!/usr/bin/env python3
"""Check that every part of the Workshop desktop is installed and working.

    workshop-check                     report (exit 1 if something needs attention)
    workshop-check --json              the same as JSON
    workshop-check --notify [--delay N]  at login: a notification only if something is wrong
    workshop-check --install-autostart   run --notify at every login (installed by install.sh)

Checks: packages, KWin effects actually loading (Better Blur DX and rounded corners must be
rebuilt after a Plasma update, or KWin silently refuses them), Workshop widgets and the live
wallpaper plugin, the patched third-party widgets (re-patch after their packages update), the
launcher, the command-line tools, and the current theme's cursor set.
"""
import json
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

REPO_PKGS = ["python-pyqt6", "python-dbus", "python-pillow", "python-numpy", "ttf-ibm-plex",
             "ttf-jetbrains-mono", "spectacle", "layer-shell-qt", "qt6-shadertools", "qt6-declarative",
             "nodejs", "pacman-contrib", "cava", "power-profiles-daemon", "gamemode"]
AUR_PKGS = ["plasma6-applets-panel-colorizer", "plasma6-applets-kurve-git", "plasma6-applets-window-title",
            "kwin-effects-better-blur-dx", "kwin-effect-rounded-corners-git", "klassy", "kando-bin",
            "konsave", "tela-circle-icon-theme-git", "bibata-cursor-theme-bin"]
# KWin effect id -> (what it is, how to fix it when it won't load)
EFFECTS = {
    "better_blur_dx": ("bar and popup blur", "rebuild it for this Plasma: paru -S kwin-effects-better-blur-dx"),
    "workshoppopups": ("popup animations", f"re-run {SCRIPTS}/workshop-kwin.sh"),
    "kwin4_effect_shapecorners": ("rounded window corners",
                                  "rebuild it for this Plasma: paru -S kwin-effect-rounded-corners-git"),
}
PATCHED = {"luisbocanegra.audio.visualizer": "audio visualizer",
           "luisbocanegra.panel.colorizer": "Panel Colorizer"}
TOOLS = ["workshop-theme", "workshop-wallpaper", "workshop-launcher", "workshop-controls", "workshop-check",
         "workshop-failed-units"]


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
    lw = (HOME / ".local/share/plasma/wallpapers/org.workshop.livewall").is_dir()
    add(lw, "widgets", "live wallpaper plugin installed" if lw else "live wallpaper plugin missing",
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


def plasma_version():
    r = run("plasmashell", "--version")
    return r.stdout.strip().split()[-1] if r.stdout.strip() else ""


def notify(problems, updated):
    """A themed Plasma notification listing what to fix; clicking it opens the full report."""
    title = (f"Plasma updated to {updated}: " if updated else "") + \
        ("1 thing needs attention" if len(problems) == 1 else f"{len(problems)} things need attention")
    body = "\n".join(f"• {m}" + (f"\n   {f}" if f else "") for _, _, m, f in problems[:4])
    run("notify-send", "--app-name=Workshop", "--icon=preferences-desktop-theme", title, body)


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
    results = checks(heal="--notify" in a)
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
        if problems:
            notify(problems, updated)
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps({"plasma": pv, "checked": time.time(),
                                     "problems": [m for _, _, m, _ in problems]}) + "\n")
    else:
        for ok, area, msg, fix in results:
            print(f"  {'✓' if ok else '✗'} {area:9} {msg}" + ("" if ok or not fix else f"\n              → {fix}"))
        print(f"\n{'All good.' if not problems else f'{len(problems)} to fix.'}")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
