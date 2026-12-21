#!/usr/bin/env python3
"""Workshop versions of Plasma's on-screen displays, log-out screen, lock screen and splash.

    workshop-shell.py          install them (safe to re-run; re-run after Plasma updates)
    workshop-shell.py --undo   go back to Plasma's own
    workshop-shell.py --check  print what's missing or out of date (exit 1 if anything)

How each one is swapped in, touching nothing else:
  - OSD (volume, brightness, mic, keyboard layout...): Plasma draws it from the QML module
    org.kde.plasma.workspace.osd. A copy of that module with Workshop QML (shell/osd) goes in
    ~/.local/share/workshop/qml, its compiled part linked to Plasma's own, and plasmashell alone
    is pointed at it (QML_IMPORT_PATH in a systemd drop-in for plasma-plasmashell.service).
  - Log-out screen: Plasma's greeter loads logout/Logout.qml from a shell package. A Workshop
    shell package (org.workshop.desktop) holds only that (shell/logout); the greeter alone is
    pointed at it (PLASMA_DEFAULT_SHELL in a per-user D-Bus service file that replaces the
    system one). plasmashell keeps using Plasma's desktop shell.
  - Lock screen: the same Workshop shell package also holds lockscreen/: Plasma's own lock
    screen files, copied fresh from Plasma (authentication stays exactly Plasma's), with only
    MainBlock.qml (the password card) replaced by shell/lockscreen. The greeter is started by
    KWin with KWin's environment, so PLASMA_DEFAULT_SHELL goes in a drop-in for
    plasma-kwin_wayland.service: it takes effect from the next login. Try it safely first:
        /usr/lib/kscreenlocker_greet --testing --shell org.workshop.desktop
  - Splash: a look-and-feel package per style (shell/splash, shell/splash-xp); workshop-theme
    sets ksplashrc to the theme's. The splash shows the theme's wallpaper through the link
    ~/.local/share/workshop/splash-wallpaper, kept by workshop-wallpaper.
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
SHELL = REPO / "shell"
DATA = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local" / "share"))
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))

OSD_SYS = Path("/usr/lib/qt6/qml/org/kde/plasma/workspace/osd")
QML_ROOT = DATA / "workshop" / "qml"
OSD_MINE = QML_ROOT / "org/kde/plasma/workspace/osd"
DROPIN = CONFIG / "systemd/user/plasma-plasmashell.service.d/workshop-osd.conf"

LOGOUT_SYS = Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents/logout")
SHELL_PKG = DATA / "plasma/shells/org.workshop.desktop"
DBUS_SERVICE = DATA / "dbus-1/services/org.kde.LogoutPrompt.service"
GREETER = "/usr/lib/ksmserver-logout-greeter"
LOGOUT_ICONS = ("moon", "reboot", "shutdown", "logout")
LOCK_SYS = Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen")
LOCK_MINE = ("MainBlock.qml",)   # the only lock screen files that are Workshop's
KWIN_DROPIN = CONFIG / "systemd/user/plasma-kwin_wayland.service.d/workshop-lockscreen.conf"

SPLASHES = {"org.workshop.splash": ("splash", "Workshop", "the theme's wallpaper with a slim accent bar"),
            "org.workshop.splash.xp": ("splash-xp", "Workshop XP", "black, a wordmark and the sliding blocks")}
SPLASH_LINK = DATA / "workshop/splash-wallpaper"


def osd_qmldir():
    """Plasma's qmldir without the line that prefers the copy compiled into the plugin."""
    return "".join(l for l in (OSD_SYS / "qmldir").read_text().splitlines(True) if not l.startswith("prefer "))


PILL_H = 60


def write_pill_frames(dest):
    """One frame image per popup width: a pill exactly that size. Plasma shapes the popup window (and
    the blur behind it) from the frame's centre image, which it stretches to the window, so each
    width needs its own pill or the ends would turn oval. Widths match OsdItem.pillWidth."""
    for w in range(220, 561):
        r = PILL_H / 2
        (dest / f"osd-pill-{w}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{PILL_H}" viewBox="0 0 {w} {PILL_H}">'
            f'<rect id="center" x="0" y="0" width="{w}" height="{PILL_H}" rx="{r:g}" ry="{r:g}"/></svg>')


def install_osd():
    if not (OSD_SYS / "qmldir").exists():
        print("osd: Plasma's OSD module isn't where expected; skipped")
        return
    shutil.rmtree(OSD_MINE, ignore_errors=True)
    OSD_MINE.mkdir(parents=True)
    for f in OSD_SYS.iterdir():   # the compiled plugin and type info stay Plasma's own
        if f.suffix not in (".qml",) and f.name != "qmldir":
            (OSD_MINE / f.name).symlink_to(f)
    (OSD_MINE / "qmldir").write_text(osd_qmldir())
    for f in (SHELL / "osd").glob("*.qml"):
        shutil.copy(f, OSD_MINE / f.name)
    write_pill_frames(OSD_MINE)
    DROPIN.parent.mkdir(parents=True, exist_ok=True)
    DROPIN.write_text("# Workshop OSD (scripts/workshop-shell.py): plasmashell only\n"
                      f"[Service]\nEnvironment=QML_IMPORT_PATH={QML_ROOT}\n")
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=False)
    print("osd: installed (plasmashell picks it up when it next starts)")


def install_logout():
    shutil.rmtree(SHELL_PKG, ignore_errors=True)
    dest = SHELL_PKG / "contents/logout"
    (dest / "images").mkdir(parents=True)
    (SHELL_PKG / "metadata.json").write_text("""{
    "KPackageStructure": "Plasma/Shell",
    "KPlugin": {
        "Description": "Workshop: the log-out and lock screens only (everything else is Plasma's desktop shell)",
        "Id": "org.workshop.desktop",
        "License": "GPL-2.0+",
        "Name": "Workshop"
    },
    "X-KDE-ParentApp": "org.kde.plasmashell",
    "X-Plasma-APIVersion": "2"
}
""")
    for f in (SHELL / "logout").glob("*.qml"):
        shutil.copy(f, dest / f.name)
    for js in ("timer.js", "controlsowner.js"):   # Plasma's helpers, current with its version
        shutil.copy(LOGOUT_SYS / js, dest / js)
    for name in LOGOUT_ICONS:
        shutil.copy(REPO / "plasmoids/shared" / f"wi-{name}.svg", dest / "images" / f"wi-{name}.svg")
    install_lockscreen()
    DBUS_SERVICE.parent.mkdir(parents=True, exist_ok=True)
    DBUS_SERVICE.write_text("[D-BUS Service]\nName=org.kde.LogoutPrompt\n"
                            f"Exec=/usr/bin/env PLASMA_DEFAULT_SHELL=org.workshop.desktop {GREETER}\n")
    reload_dbus()
    print("log-out screen: installed")


def install_lockscreen():
    """Plasma's lock screen with the Workshop password card, in the Workshop shell package."""
    if not (LOCK_SYS / "LockScreen.qml").exists():
        print("lock screen: Plasma's lock screen isn't where expected; skipped")
        return
    dest = SHELL_PKG / "contents/lockscreen"
    shutil.rmtree(dest, ignore_errors=True)
    shutil.copytree(LOCK_SYS, dest)
    for name in LOCK_MINE:
        shutil.copy(SHELL / "lockscreen" / name, dest / name)
    KWIN_DROPIN.parent.mkdir(parents=True, exist_ok=True)
    KWIN_DROPIN.write_text("# Workshop lock screen (scripts/workshop-shell.py): KWin starts the lock screen greeter\n"
                           "[Service]\nEnvironment=PLASMA_DEFAULT_SHELL=org.workshop.desktop\n")
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=False)
    print("lock screen: installed (used from the next login)")


def reload_dbus():
    subprocess.run(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                    "org.freedesktop.DBus", "ReloadConfig"], capture_output=True)
    subprocess.run(["pkill", "-x", "ksmserver-logou"], capture_output=True)   # next prompt starts afresh


def install_splashes():
    for pid, (folder, name, desc) in SPLASHES.items():
        pkg = DATA / "plasma/look-and-feel" / pid
        shutil.rmtree(pkg, ignore_errors=True)
        (pkg / "contents/splash").mkdir(parents=True)
        (pkg / "metadata.json").write_text(f"""{{
    "KPackageStructure": "Plasma/LookAndFeel",
    "KPlugin": {{
        "Description": "Workshop splash screen only: {desc}",
        "Id": "{pid}",
        "License": "GPL-2.0+",
        "Name": "{name} splash"
    }},
    "X-Plasma-APIVersion": "2"
}}
""")
        shutil.copy(SHELL / folder / "Splash.qml", pkg / "contents/splash/Splash.qml")
    # the wallpaper link: the lock screen's image is the theme's first-screen wallpaper
    if not SPLASH_LINK.exists():
        img = subprocess.run(["kreadconfig6", "--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper",
                              "--group", "org.kde.image", "--group", "General", "--key", "Image"],
                             capture_output=True, text=True).stdout.strip().removeprefix("file://")
        if img and Path(img).is_file():
            link_splash_wallpaper(img)
    print("splash: installed")


def link_splash_wallpaper(path):
    SPLASH_LINK.parent.mkdir(parents=True, exist_ok=True)
    tmp = SPLASH_LINK.with_name(".splash-wallpaper.tmp")
    tmp.unlink(missing_ok=True)
    tmp.symlink_to(Path(path).resolve())
    tmp.replace(SPLASH_LINK)


def check():
    """[(problem, fix)] for workshop-check."""
    out = []
    fix = f"run {REPO}/scripts/workshop-shell.py"
    if (OSD_SYS / "qmldir").exists():
        if not DROPIN.exists() or not (OSD_MINE / "qmldir").exists():
            out.append(("Workshop OSD isn't installed", fix))
        elif (OSD_MINE / "qmldir").read_text() != osd_qmldir() or \
                any(not (OSD_MINE / f.name).exists() for f in OSD_SYS.iterdir() if f.suffix != ".qml"):
            out.append(("Plasma's OSD module changed since the Workshop OSD was installed", fix))
    if not (SHELL_PKG / "contents/logout/Logout.qml").exists() or not DBUS_SERVICE.exists():
        out.append(("Workshop log-out screen isn't installed", fix))
    elif any((LOGOUT_SYS / js).read_bytes() != (SHELL_PKG / "contents/logout" / js).read_bytes()
             for js in ("timer.js", "controlsowner.js") if (LOGOUT_SYS / js).exists()):
        out.append(("Plasma's log-out screen changed since the Workshop one was installed", fix))
    lock = SHELL_PKG / "contents/lockscreen"
    if (LOCK_SYS / "LockScreen.qml").exists():
        if not (lock / "MainBlock.qml").exists() or not KWIN_DROPIN.exists():
            out.append(("Workshop lock screen isn't installed", fix))
        else:
            stale = [f.name for f in LOCK_SYS.iterdir() if f.is_file() and f.name not in LOCK_MINE
                     and (not (lock / f.name).exists() or (lock / f.name).read_bytes() != f.read_bytes())]
            if stale:
                out.append(("Plasma's lock screen changed since the Workshop one was installed", fix))
    for pid in SPLASHES:
        if not (DATA / "plasma/look-and-feel" / pid / "contents/splash/Splash.qml").exists():
            out.append((f"splash {pid} isn't installed", fix))
    return out


def fall_back_if_stale():
    """After a Plasma update changed what a Workshop screen replaces, use Plasma's own until the
    Workshop one is re-installed: remove the Workshop copy (the OSD module, the log-out or lock
    screen folder). Everything falls back to Plasma's own by itself; for the lock screen this
    keeps locking working. Run by workshop-check at login. Returns what was switched back."""
    back = []
    for msg, _ in check():
        if "changed since" not in msg:
            continue
        if "OSD" in msg:
            shutil.rmtree(OSD_MINE, ignore_errors=True)
            back.append("volume/brightness popups")
        elif "log-out" in msg:
            shutil.rmtree(SHELL_PKG / "contents/logout", ignore_errors=True)
            back.append("log-out screen")
        elif "lock screen" in msg:
            shutil.rmtree(SHELL_PKG / "contents/lockscreen", ignore_errors=True)
            back.append("lock screen")
    return back


def undo():
    shutil.rmtree(OSD_MINE, ignore_errors=True)
    DROPIN.unlink(missing_ok=True)
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=False)
    shutil.rmtree(SHELL_PKG, ignore_errors=True)
    KWIN_DROPIN.unlink(missing_ok=True)
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=False)
    DBUS_SERVICE.unlink(missing_ok=True)
    reload_dbus()
    for pid in SPLASHES:
        shutil.rmtree(DATA / "plasma/look-and-feel" / pid, ignore_errors=True)
    subprocess.run(["kwriteconfig6", "--file", "ksplashrc", "--group", "KSplash", "--key", "Theme",
                    "org.kde.breeze.desktop"], check=False)
    SPLASH_LINK.unlink(missing_ok=True)
    print("Plasma's own OSD, log-out screen, lock screen and splash are back "
          "(the OSD and lock screen after logging out and in)")


def main():
    if "-h" in sys.argv or "--help" in sys.argv:
        sys.exit(__doc__)
    if "--undo" in sys.argv:
        undo()
    elif "--check" in sys.argv:
        problems = check()
        for p, f in problems:
            print(f"{p}\n  → {f}")
        sys.exit(1 if problems else 0)
    else:
        install_osd()
        install_logout()
        install_splashes()


if __name__ == "__main__":
    main()
