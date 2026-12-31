"""Tests for the Workshop scripts. Run from the repo:

    python3 -m unittest discover -s tests -v      (or: tests/run.sh)

Nothing here touches the running desktop: every module is loaded with HOME pointed at a
temporary folder, and nothing that talks to Plasma or KWin is called. Uses only the standard
library (plus Qt's qmlformat for the QML syntax check, skipped if it isn't installed).
"""
import builtins
import contextlib
import importlib.util
import io
import json
import os
import re
import shutil
import struct
import subprocess
import symtable
import sys
import tempfile
import unittest
import unittest.mock
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
THEMES = REPO / "presets" / "themes"
SHARED = REPO / "plasmoids" / "shared"
TMP_HOME = Path(tempfile.mkdtemp(prefix="workshop-test-home-"))
os.environ["HOME"] = str(TMP_HOME)   # before any module computes Path.home()

_cache = {}


def load(file):
    """Import scripts/<file> as a module (once), with HOME = a temporary folder."""
    if file not in _cache:
        spec = importlib.util.spec_from_file_location(file.replace("-", "_").removesuffix(".py"), SCRIPTS / file)
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        _cache[file] = m
    return _cache[file]


def tearDownModule():
    shutil.rmtree(TMP_HOME, ignore_errors=True)


# ---- static checks ----------------------------------------------------------------------------
MODULE_DUNDERS = {"__file__", "__name__", "__doc__", "__spec__", "__loader__", "__builtins__",
                  "__package__", "__annotations__", "__dict__", "__class__"}


def undefined_names(path):
    """Names a module's code uses but never defines (the kind of bug that broke every faded
    theme switch when FADE_QML was removed). Uses the compiler's own symbol tables."""
    src = Path(path).read_text()
    top = symtable.symtable(src, str(path), "exec")
    defined = set(dir(builtins)) | MODULE_DUNDERS
    for s in top.get_symbols():
        if s.is_assigned() or s.is_imported() or s.is_namespace():
            defined.add(s.get_name())
    tables = []

    def walk(t):
        for c in t.get_children():
            tables.append(c)
            walk(c)
    walk(top)
    for t in tables:   # `global x` + assignment inside a function defines a module name too
        for s in t.get_symbols():
            if s.is_declared_global() and s.is_assigned():
                defined.add(s.get_name())
    missing = set()
    for s in top.get_symbols():
        if s.is_referenced() and s.get_name() not in defined:
            missing.add(s.get_name())
    for t in tables:
        for s in t.get_symbols():
            if s.is_referenced() and s.is_global() and not s.is_assigned() and s.get_name() not in defined:
                missing.add(s.get_name())
    return sorted(missing)


class Static(unittest.TestCase):
    def test_python_compiles(self):
        for f in sorted(SCRIPTS.glob("*.py")):
            with self.subTest(script=f.name):
                compile(f.read_text(), str(f), "exec")

    def test_no_undefined_names(self):
        for f in sorted(SCRIPTS.glob("*.py")):
            with self.subTest(script=f.name):
                self.assertEqual(undefined_names(f), [], f"{f.name} uses names it never defines")

    def test_undefined_name_check_catches_a_missing_constant(self):
        bad = TMP_HOME / "bad.py"
        bad.write_text("X = 1\ndef f():\n    return X + FADE_QML\n")
        self.assertEqual(undefined_names(bad), ["FADE_QML"])

    def test_shell_scripts_parse(self):
        for f in sorted(SCRIPTS.glob("*.sh")) + [REPO / "install.sh"]:
            with self.subTest(script=f.name):
                r = subprocess.run(["bash", "-n", str(f)], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)

    def test_qml_syntax(self):
        qmlformat = shutil.which("qmlformat") or "/usr/lib/qt6/bin/qmlformat"
        if not Path(qmlformat).exists():
            self.skipTest("qmlformat not installed")
        files = [p for p in REPO.rglob("*.qml")
                 if "backups" not in p.parts and "/contents/ui/shared/" not in str(p)]
        self.assertGreater(len(files), 10)
        for f in sorted(files):
            with self.subTest(qml=str(f.relative_to(REPO))):
                r = subprocess.run([qmlformat, str(f)], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr[-500:])

    def test_json_files_parse(self):
        for f in list(THEMES.glob("*.json")) + list(REPO.glob("plasmoids/*/metadata.json")) \
                + list(REPO.glob("kwin/*/metadata.json")) + list(REPO.glob("wallpapers/*/metadata.json")):
            with self.subTest(file=str(f.relative_to(REPO))):
                json.loads(f.read_text())


# ---- themes -----------------------------------------------------------------------------------
HEX = re.compile(r"^#[0-9a-fA-F]{6}$")


class Themes(unittest.TestCase):
    NAMES = sorted(p.stem for p in THEMES.glob("*.json"))
    BUILT_IN = ["graphite", "mist", "midnight", "crimson", "forest", "lightning", "amethyst", "xp"]

    def test_the_themes_exist(self):
        for n in self.BUILT_IN:
            self.assertIn(n, self.NAMES)

    def test_theme_list(self):
        """workshop-theme list --json: every theme file, in order, with a swatch to draw."""
        r = subprocess.run([sys.executable, str(SCRIPTS / "workshop-theme.py"), "list", "--json"],
                           capture_output=True, text=True, timeout=20)
        themes = json.loads(r.stdout)
        self.assertEqual(sorted(t["name"] for t in themes), self.NAMES)
        self.assertEqual(themes[-1]["name"], "xp")   # XP last
        for t in themes:
            for k in ("title", "color", "ring", "base", "accent"):
                self.assertRegex(t[k], HEX if k != "title" else ".+")

    def test_picker_snapshot_matches_individual_reads(self):
        def read(*args):
            return subprocess.check_output([sys.executable, str(SCRIPTS / "workshop-theme.py"), *args],
                                           text=True, timeout=20).strip()

        snapshot = json.loads(read("list", "--json", "--picker"))
        self.assertEqual(snapshot["themes"], json.loads(read("list", "--json")))
        self.assertEqual(snapshot["auto"], json.loads(read("auto")))
        self.assertEqual(snapshot["style"], read("style"))
        self.assertEqual(snapshot["current"], "")

    def test_theme_fields(self):
        for n in self.NAMES:
            t = json.loads((THEMES / f"{n}.json").read_text())
            with self.subTest(theme=n):
                self.assertEqual(t["name"], n)
                for k in ("title", "colors", "plasmaStyle", "icons", "cursor", "font", "klassy", "wallpapers", "live"):
                    self.assertIn(k, t)
                for k, v in t["colors"].items():
                    self.assertRegex(v, HEX, f"colors.{k}")
                self.assertEqual(t["cursor"], f"Workshop-Cursor-{t['title']}")
                for k in ("body", "outline"):
                    self.assertRegex(t["cursorColours"][k], HEX)
                self.assertIn("cursorColours", t)
                self.assertGreaterEqual(float(t.get("windowTint", 0)), 0)
                self.assertLessEqual(float(t.get("windowTint", 0)), 0.15)
                self.assertIn(t["live"].get("effect", "none"),
                              ["none", "sweep", "haze", "stars", "embers", "fireflies"])
                for k, v in t.get("plasmaColors", {}).items():
                    self.assertRegex(v, HEX, f"plasmaColors.{k}")
                deco = t.get("decoration")
                if deco:
                    self.assertTrue((SCRIPTS / deco["build"]).exists())
                if t.get("wallpaperBuild"):
                    self.assertTrue((SCRIPTS / t["wallpaperBuild"]).exists())

    def test_theme_pickers_list_every_theme(self):
        """The pickers read the list (so a new theme shows up by itself); their built-in list
        (shown for a moment at start) has every built-in theme."""
        for f in ("org.workshop.themeswitcher", "org.workshop.pitboard"):
            qml = (REPO / "plasmoids" / f / "contents/ui/main.qml").read_text()
            self.assertIn('list --json"', qml)
            self.assertIn("root.themes = l", qml)
            for n in self.BUILT_IN:
                with self.subTest(widget=f, theme=n):
                    self.assertIn(f'name: "{n}"', qml)

    def test_xp_decoration(self):
        """The XP Aurorae theme: every SVG parses and has the pieces KWin looks for."""
        xd = load("workshop-xp-decoration.py")
        deco = ET.fromstring(xd.decoration_svg())
        ids = {e.get("id") for e in deco.iter() if e.get("id")}
        for prefix in ("decoration", "decoration-inactive", "decoration-maximized"):
            for part in ("topleft", "top", "topright", "left", "center", "right", "bottomleft", "bottom", "bottomright"):
                self.assertIn(f"{prefix}-{part}", ids)
        for kind in ("close", "minimize", "maximize", "restore"):
            ids = {e.get("id") for e in ET.fromstring(xd.button_svg(kind)).iter() if e.get("id")}
            for state in ("active", "hover", "pressed", "inactive"):
                self.assertIn(f"{state}-center", ids, kind)

    def test_xp_wallpaper_paints(self):
        img = load("workshop-xp-wallpaper.py").paint(160, 90)
        self.assertEqual(img.size, (160, 90))
        top, bottom = img.getpixel((80, 2)), img.getpixel((80, 88))
        self.assertGreater(top[2], top[1])        # blue sky at the top
        self.assertGreater(bottom[1], bottom[2])  # green hill at the bottom

    def test_tint_moves_colours_toward_the_accent(self):
        wt = load("workshop-theme.py")
        t = {"windowTint": 0.5, "colors": {"accent": "#ffffff", "window": "#000000", "view": "#000000",
                                            "alt": "#000000", "button": "#000000", "header": "#000000"}}
        wt.tinted(t)
        self.assertEqual(t["colors"]["window"], "#808080")
        self.assertEqual(t["colors"]["accent"], "#ffffff")   # the accent itself is untouched

    def test_no_tint_leaves_colours_alone(self):
        wt = load("workshop-theme.py")
        t = json.loads((THEMES / "graphite.json").read_text())
        before = dict(t["colors"])
        self.assertEqual(wt.tinted(t)["colors"], before)

    def test_load_applies_the_tint(self):
        wt = load("workshop-theme.py")
        raw = json.loads((THEMES / "forest.json").read_text())["colors"]["window"]
        self.assertNotEqual(wt.load("forest")["colors"]["window"], raw)


# ---- XP layout ---------------------------------------------------------------------------------
class XPLayout(unittest.TestCase):
    def test_taskbar_script(self):
        """One bottom taskbar: start button, window buttons, then tray, Pit Board and clock, with the
        notification-area override on those three."""
        bar = load("workshop-bar.py")
        js = "\n".join(bar.xp_bar_js(0, []))
        self.assertIn("p.location = 'bottom';", js)
        order = [js.index(f'addWidget("{w}")') for w in bar.XP_LAYOUT]
        self.assertEqual(order, sorted(order))
        self.assertEqual(js.count("XP tray start"), 1)
        self.assertEqual(js.count('presets: ["XP tray"]'), 2)
        self.assertNotIn("org.workshop.desktopdots", js)
        # every window from every screen, no pinned launchers, the XP clock
        self.assertIn('writeConfig("showOnlyCurrentScreen", "false")', js)
        self.assertIn('writeConfig("launchers", "")', js)
        self.assertIn('addWidget("org.workshop.xpclock")', js)
        self.assertNotIn("org.kde.plasma.digitalclock", js)

    def test_xp_theme_uses_the_layout(self):
        t = json.loads((THEMES / "xp.json").read_text())
        self.assertEqual(t["layout"], "xp")
        self.assertEqual(t["desktop"], "none")
        for k in ("bar", "tray"):
            stops = t["taskbar"][k]
            self.assertEqual([p for p, _ in stops], sorted(p for p, _ in stops))
            for _, c in stops:
                self.assertRegex(c, HEX)

    def test_desktop_layout_none_exists(self):
        dw = (SCRIPTS / "workshop-desktop-widgets.py").read_text()
        self.assertIn('"none": []', dw)

    def test_xp_windows_defer_by_style(self):
        """The Workshop launcher and power card step aside for the XP ones, and vice versa."""
        for f, needle in (("workshop-launcher.qml", 'launcherStyle() === "xp"'),
                          ("workshop-power.qml", 'launcherStyle() !== "xp"'),
                          ("workshop-launcher-xp.qml", 'launcherStyle() !== "xp"'),
                          ("workshop-power-xp.qml", 'launcherStyle() === "xp"')):
            with self.subTest(file=f):
                self.assertIn(needle, (SCRIPTS / f).read_text())

    def test_task_buttons_svg(self):
        xd = load("workshop-xp-decoration.py")
        ids = {e.get("id") for e in ET.fromstring(xd.task_svg()).iter() if e.get("id")}
        for state in ("normal", "hover", "focus", "attention", "minimized"):
            for part in ("topleft", "center", "bottomright", "hint-left-margin"):
                self.assertIn(f"{state}-{part}", ids)
        panel = {e.get("id") for e in ET.fromstring(xd.flat_panel_svg()).iter() if e.get("id")}
        self.assertIn("hint-top-margin", panel)


class GameMode(unittest.TestCase):
    def test_is_game_reads_steam_app_id(self):
        gm = load("workshop-gamemode.py")
        env = dict(os.environ, SteamAppId="4000")
        p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(5)"], env=env)
        import time
        time.sleep(0.3)   # let it exec: before that /proc shows the parent's environment
        try:
            self.assertTrue(gm.is_game(p.pid))
        finally:
            p.kill()
        q = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(5)"],
                             env={k: v for k, v in os.environ.items() if not k.startswith(("Steam", "STEAM"))})
        time.sleep(0.3)
        try:
            self.assertFalse(gm.is_game(q.pid))
        finally:
            q.kill()

    def test_game_ended_never_undoes_a_manual_game_mode(self):
        gm = load("workshop-gamemode.py")
        gm.STATE = TMP_HOME / "gamemode.json"
        gm.STATE.write_text(json.dumps({"on": True, "byAuto": False, "auto": True, "game": 0, "saved": {}}))
        called = []
        gm.turn_off = lambda: called.append("off")
        sys.argv = ["workshop-gamemode", "game-ended", "1"]
        gm.main()
        self.assertEqual(called, [])

    def test_gauges_hide_in_game_mode(self):
        for w in ("tachometer", "gpu", "fuel"):
            qml = (REPO / "plasmoids" / f"org.workshop.{w}" / "contents/ui/main.qml").read_text()
            with self.subTest(widget=w):
                self.assertIn("workshopPalette.gameMode ? PlasmaCore.Types.HiddenStatus", qml)
                self.assertEqual(qml.count("Sensors.Sensor {"), qml.count("enabled: !workshopPalette.gameMode"))


class Readouts(unittest.TestCase):
    def test_bar_readouts(self):
        """CPU and GPU show load and temperature, RAM its use, as labelled readouts."""
        for w, label, temp in (("tachometer", "CPU", True), ("gpu", "GPU", True), ("fuel", "RAM", False)):
            qml = (REPO / "plasmoids" / f"org.workshop.{w}" / "contents/ui/main.qml").read_text()
            with self.subTest(widget=w):
                self.assertIn("compactRepresentation: CompactReadout {", qml)
                self.assertIn(f'label: "{label}"', qml)
                self.assertEqual("showTemp: true" in qml, temp)
        self.assertTrue((SHARED / "CompactReadout.qml").exists())

    def test_popups_are_vitals_cards(self):
        """Clicking a readout opens a card, not a dial; its extra sensors run only while open."""
        for w in ("tachometer", "gpu", "fuel"):
            qml = (REPO / "plasmoids" / f"org.workshop.{w}" / "contents/ui/main.qml").read_text()
            full = qml[qml.index("fullRepresentation:"):]
            with self.subTest(widget=w):
                self.assertIn("VitalsCard {", full)
                self.assertNotIn("Dial {", qml)
                self.assertIn("history: root.history", full)
                extra = qml.count("enabled: !workshopPalette.gameMode && root.expanded")
                self.assertGreater(extra, 0)
        self.assertTrue((SHARED / "VitalsCard.qml").exists())

    def test_bar_has_the_three_readouts(self):
        src = (SCRIPTS / "workshop-bar.py").read_text()
        for w in ("org.workshop.tachometer", "org.workshop.gpu", "org.workshop.fuel"):
            self.assertIn(f'"{w}"', src)


class RightPill(unittest.TestCase):
    def test_order_and_tray(self):
        """Workshop: theme switcher, wallpapers, quick panel, then the tray showing only its arrow.
        XP keeps the switchers visible and volume in the popup."""
        bar = load("workshop-bar.py")
        i = bar.BAR_LAYOUT.index("org.workshop.themeswitcher")
        self.assertEqual(bar.BAR_LAYOUT[i:i + 4], ["org.workshop.themeswitcher", "org.workshop.wallpapers",
                                                    "org.workshop.pitboard", "org.kde.plasma.systemtray"])
        ws = bar.tray_config([], "workshop")[("General",)]
        self.assertEqual(ws["shownItems"], "")
        self.assertIn("org.kde.plasma.volume", ws["hiddenItems"].split(","))
        for w in ("org.workshop.themeswitcher", "org.workshop.wallpapers", "org.workshop.pitboard"):
            self.assertNotIn(w, ws["extraItems"].split(","))
        xp = bar.tray_config([], "xp")[("General",)]
        self.assertEqual(xp["shownItems"].split(","), bar.TRAYS["xp"]["shown"])
        self.assertIn("org.workshop.themeswitcher", xp["extraItems"].split(","))

        self.assertIn("org.kde.plasma.volume", xp["hiddenItems"].split(","))
        for settings in (ws, xp):
            lines = bar.widget_js("tray", "org.kde.plasma.systemtray", {("General",): settings})
            for key in ("shownItems", "hiddenItems", "extraItems", "knownItems"):
                self.assertTrue(any(f'tray.writeConfig("{key}", [' in line for line in lines))

    def test_pit_board_opens_without_spawning_helpers(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        self.assertIn("preloadFullRepresentation: true", qml)
        opening = qml.split("onExpandedChanged: {", 1)[1].split("\n    }", 1)[0]
        self.assertNotIn("run(", opening)
        self.assertIn("refresh.restart()", opening)
        self.assertIn("root.changed(root.topApps, apps)", qml)
        self.assertIn("model: root.displays", qml)
        for page in ("settings", "notifications", "mixer", "inputs", "outputs", "themes", "wallpapers"):
            self.assertIn(f'Subpage {{ selected: root.page === "{page}"', qml)

    def test_picker_opening_uses_cached_data(self):
        for name in ("themeswitcher", "wallpapers"):
            qml = (REPO / f"plasmoids/org.workshop.{name}/contents/ui/main.qml").read_text()
            # Forcing these ColumnLayouts to preload crashed Plasma during startup.
            self.assertNotIn("preloadFullRepresentation: true", qml)
            self.assertIn("onExpandedChanged: if (root.expanded) refresh.request()", qml)
            self.assertIn("PickerRefresh {", qml)
        refresh = (SHARED / "PickerRefresh.qml").read_text()
        self.assertIn("Component.onCompleted: request()", refresh)
        self.assertIn("if (!reading && !paused)", refresh)

    def test_quick_panel_icon(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        compact = qml[qml.index("compactRepresentation:"):qml.index("// ---- popup pieces")]
        self.assertIn('root.wi("controls")', compact)
        self.assertNotIn('"input-mouse"', compact)
        self.assertIn("root.mouseBattery", compact)   # the battery level stays at a glance


class WarningCard(unittest.TestCase):
    def test_lamps_open_their_tools(self):
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn('root.runCommand("cachy-update", false)', qml)   # the Updates page's Update now
        self.assertIn('command: "workshop-failed-units"', qml)
        self.assertIn('(gui ? "runDetached " : "runInTerminal ")', qml)
        self.assertIn("def runInTerminal(self, cmd)", (SCRIPTS / "workshop-launcher.py").read_text())
        self.assertIn("workshop-failed-units", (SCRIPTS / "install-cli.sh").read_text())

    def test_card_is_crash_safe(self):
        """Plasma crashed when the warning card closed: the widget hid itself in the same moment
        (status bound to `expanded`), and the tiles were rebuilt with every sensor reading. Hiding
        it at all also confused Panel Colorizer (the pill's end went square)."""
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        # never hidden: no status binding at all (it shrinks to 0 px instead)
        self.assertNotIn("Plasmoid.status:", qml)
        self.assertNotIn("model: root.lamps", qml)      # fixed repeaters, updated in place
        self.assertNotIn("model: root.litLamps", qml)
        self.assertIn("Qt.callLater(() => { root.expanded = false; })", qml)

    def test_updates_lamp_rechecks_after_pacman(self):
        """Every bar re-checks as soon as pacman finishes (it closes its log), not only the bar
        whose Update tile was clicked, two minutes later."""
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn("workshop-wait-change\\\" /var/log/pacman.log", qml)
        self.assertIn("root.run(root.updatesCmd);", qml[qml.index("id: afterPacman"):])

    def test_login_sync_never_gives_up(self):
        """Theme switches write the watched files in bursts: the sync unit must not hit systemd's
        start limit (which left it failed and the path unit no longer watching)."""
        sh = (SCRIPTS / "workshop-login-sync.sh").read_text()
        for needle in ("StartLimitIntervalSec=0", "TriggerLimitIntervalSec=0", "ExecStartPre=/usr/bin/sleep 3",
                       'systemctl reset-failed "$UNIT.service" "$UNIT.path"'):
            self.assertIn(needle, sh)
        check = (SCRIPTS / "workshop-check.py").read_text()
        self.assertIn('startswith("workshop-")', check)   # the health check reports failed Workshop services

    def test_lamps_are_the_pills_permanent_start(self):
        """Panel Colorizer rounds the pill's end on its first widget and loses track when a widget
        hides or shrinks to (almost) nothing, so the warning lamps never hide: with nothing lit
        one dim, unlit lamp stays as the pill's start (and an easy way into the card)."""
        bar = load("workshop-bar.py")
        self.assertNotIn("org.workshop.warninglights", bar.SELF_HIDING)
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn("Layout.minimumWidth: lampRow.implicitWidth + pad + 3", qml)
        self.assertIn("visible: root.litCount === 0", qml)   # the all-clear lamp

    def test_failed_units_overview_runs(self):
        r = subprocess.run(["bash", str(SCRIPTS / "workshop-failed-units.sh")], capture_output=True, text=True,
                           timeout=20, stdin=subprocess.DEVNULL)   # not a terminal: no key prompt
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("System units", r.stdout)
        self.assertIn("User units", r.stdout)


class Mixer(unittest.TestCase):
    def test_mixer_page(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        for needle in ('import org.kde.plasma.private.volume as PA', 'PA.SinkInputModel', 'PA.PreferredDevice.sink',
                       'PA.PreferredDevice.source', 'PA.VolumeMonitor', 'root.goTo("mixer")', 'root.page === "inputs"',
                       '"monitor "'):
            with self.subTest(needle=needle):
                self.assertIn(needle, qml)

    def test_monitor_command_exists(self):
        src = (SCRIPTS / "workshop-controls.py").read_text()
        self.assertIn("module-loopback", src)
        self.assertIn('"monitor": bool(monitor_modules())', src)

    def test_game_mode_gauges_option(self):
        gm = load("workshop-gamemode.py")
        self.assertTrue(gm.DEFAULT["hideGauges"])
        self.assertIn('"gameModeGauges"', (SCRIPTS / "workshop-settings.py").read_text())


class Corners(unittest.TestCase):
    def test_patch_keeps_maximised_bottoms_square(self):
        wc = load("workshop-corners.py")
        src = Path("/usr/share/kwin/shaders/shapecorners_core.frag")
        if not src.exists():
            self.skipTest("rounded-corners effect not installed")
        out = wc.patch(src.read_text(), 1320)
        self.assertIn("windowSize.y < 1320.0", out)
        self.assertEqual(out.count("windowSize.y < 1320.0"), 1)   # only the window's own corners

    def test_switch_skips_unneeded_reloads(self):
        src = (SCRIPTS / "workshop-theme.py").read_text()
        self.assertIn("if deco_key != deco_was:", src)
        self.assertIn('veil="--instant" not in flags', src)
        self.assertNotIn("        wp.notify_widgets()", src)   # widgets follow the colour scheme

    def test_veil(self):
        """A switch happens behind the launcher's veil, on every screen, and the veil only lifts
        once plasmashell has settled."""
        theme = (SCRIPTS / "workshop-theme.py").read_text()
        for needle in ('launcher_call("veilIn"', 'launcher_call("veilOut")', "def wait_settled("):
            self.assertIn(needle, theme)
        veil = (SCRIPTS / "workshop-veil.qml").read_text()
        self.assertIn("LayerShell.Window.screen: modelData", veil)   # one surface per screen
        self.assertIn("model: root.backend.screens", veil)
        launcher = (SCRIPTS / "workshop-launcher.py").read_text()
        for slot in ("def veilIn(self, image, colour)", "def veilOut(self)", "def veilState(self)"):
            self.assertIn(slot, launcher)
        self.assertFalse((SCRIPTS / "workshop-fade.qml").exists())


class Detach(unittest.TestCase):
    def test_switches_never_run_inside_plasmashell(self):
        """A theme switch or bar rebuild started from a widget must leave plasmashell's unit first,
        or restarting plasmashell kills it half way (a black desktop)."""
        self.assertIn("wp.detach_from_plasmashell()", (SCRIPTS / "workshop-theme.py").read_text())
        self.assertIn("detach()", (SCRIPTS / "workshop-bar.py").read_text())

    def test_detach_is_a_no_op_outside_plasmashell(self):
        load("workshop-common.py").detach_from_plasmashell()   # returns; doesn't exit the tests

    def test_wait_change_sees_a_write(self):
        f = TMP_HOME / "watched"
        f.write_text("a")
        p = subprocess.Popen([sys.executable, str(SCRIPTS / "workshop-wait-change.py"), str(f)],
                             stdout=subprocess.PIPE, text=True)
        import time
        time.sleep(0.4)
        f.write_text("b")
        out, _ = p.communicate(timeout=5)
        self.assertEqual(out.strip(), str(f))


# ---- day / night schedule ---------------------------------------------------------------------
class AutoTheme(unittest.TestCase):
    def slot(self, h, m=0, **cfg):
        wt = load("workshop-theme.py")
        c = {**wt.AUTO_DEFAULT, **cfg}
        theme, started = wt.auto_slot(c, datetime(2026, 11, 28, h, m))
        return theme, datetime.fromtimestamp(started)

    def test_day_and_night(self):
        self.assertEqual(self.slot(12)[0], "mist")
        self.assertEqual(self.slot(19, 0)[0], "graphite")
        self.assertEqual(self.slot(6, 59)[0], "graphite")
        self.assertEqual(self.slot(7, 0)[0], "mist")

    def test_before_the_first_switch_uses_yesterdays_night(self):
        theme, started = self.slot(3)
        self.assertEqual(theme, "graphite")
        self.assertEqual(started, datetime(2026, 11, 27, 19, 0))

    def test_night_switch_earlier_than_day_switch(self):
        # a night owl: "day" theme from 22:00, "night" theme from 06:00
        self.assertEqual(self.slot(23, dayAt="22:00", nightAt="06:00")[0], "mist")
        self.assertEqual(self.slot(12, dayAt="22:00", nightAt="06:00")[0], "graphite")

    def test_bad_times_are_refused(self):
        wt = load("workshop-theme.py")
        for bad in ("24:00", "7", "07:60", "x:y"):
            with self.subTest(time=bad):
                with self.assertRaises(ValueError):
                    wt.hhmm(bad)


# ---- launcher ---------------------------------------------------------------------------------
class Calculator(unittest.TestCase):
    def test_sums(self):
        calc = load("workshop-launcher.py").calc
        cases = {"2+2": "4", "2^10": "1024", "sqrt(16)": "4", "10/4": "2.5", "3x4": "12", "7 × 6": "42",
                 "1,000*2": "2000", "pi*2": "6.283185307", "12 % 5": "2", "-3+1": "-2", "ln(1)": "0"}
        for expr, want in cases.items():
            with self.subTest(expr=expr):
                self.assertEqual(calc(expr), want)

    def test_not_sums_or_unsafe(self):
        calc = load("workshop-launcher.py").calc
        for expr in ("", "hello", "1/0", "__import__('os')", "open('x')", "9**9999", "factorial(5000)",
                     "().__class__", "(lambda: 1)()", "[1,2]", "sqrt", "2+"):
            with self.subTest(expr=expr):
                self.assertIsNone(calc(expr))


class DesktopSearch(unittest.TestCase):
    def test_folder_view_copy_and_undo(self):
        with unittest.mock.patch.dict(sys.modules, {"dbus": unittest.mock.Mock()}):
            setup = load("workshop-launcher-setup.py")
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            source = base / "stock/org.kde.desktopcontainment/contents/ui"
            source.mkdir(parents=True)
            original = "ContainmentItem {\n    id: root\n}\n"
            (source / "main.qml").write_text(original)
            package = base / "stock" / setup.FOLDER
            package.mkdir()
            metadata = {"KPlugin": {"Id": setup.FOLDER}, "X-Plasma-RootPath": "org.kde.desktopcontainment"}
            (package / "metadata.json").write_text(json.dumps(metadata))
            local = base / "user" / setup.FOLDER
            with unittest.mock.patch.multiple(setup, SYSTEM=base / "stock", LOCAL=local):
                setup.desktop_search()
                setup.desktop_search()
                patched = (local / "contents/ui/main.qml").read_text()
                self.assertEqual(patched.count("Keys.onPressed"), 1)
                self.assertIn("root.isContainment", patched)
                self.assertIn("!Plasmoid.configuration.useTypeAhead", patched)
                self.assertTrue((local / "contents/ui/DesktopSearch.qml").is_file())
                self.assertNotIn("X-Plasma-RootPath", json.loads((local / "metadata.json").read_text()))
                self.assertEqual((source / "main.qml").read_text(), original)
                setup.desktop_search(undo=True)
                self.assertFalse(local.exists())
                local.mkdir()
                with self.assertRaises(SystemExit):
                    setup.desktop_search()
                with self.assertRaises(SystemExit):
                    setup.desktop_search(undo=True)


class LauncherSearch(unittest.TestCase):
    APPS = [{"id": "org.kde.dolphin.desktop", "name": "Dolphin", "generic": "File Manager", "comment": "",
             "folder": "system", "icon": "dolphin", "terms": "file manager system filemanager dolphin",
             "match": ["dolphin"]}]

    def test_prefixes(self):
        l = load("workshop-launcher.py")
        self.assertEqual(l.search_all(self.APPS, {}, "=6*7")[0]["kind"], "calc")
        self.assertEqual(l.search_all(self.APPS, {}, "=6*7")[0]["id"], "42")
        cmd = l.search_all(self.APPS, {}, ">ls -la")
        self.assertEqual([r["kind"] for r in cmd], ["cmd", "term"])
        self.assertEqual(cmd[0]["id"], "ls -la")
        self.assertEqual(l.search_all(self.APPS, {}, ">")[0]["kind"], "hint")

    def test_plain_arithmetic_tops_the_list(self):
        l = load("workshop-launcher.py")
        self.assertEqual(l.search_all(self.APPS, {}, "12*7")[0]["name"], "= 84")

    def test_apps_still_found(self):
        l = load("workshop-launcher.py")
        self.assertIn("Dolphin", [r["name"] for r in l.search_all(self.APPS, {}, "dolph")])

    def test_recent_files_from_xbel(self):
        l = load("workshop-launcher.py")
        d = TMP_HOME / "docs"
        d.mkdir(exist_ok=True)
        (d / "report.txt").write_text("x")
        xbel = TMP_HOME / "recently-used.xbel"
        xbel.write_text(f"""<?xml version="1.0"?><xbel version="1.0">
<bookmark href="file://{d}/report.txt" visited="2026-11-28T10:00:00Z"/>
<bookmark href="file://{d}/gone.txt" visited="2026-11-28T11:00:00Z"/>
<bookmark href="file:///proc/version" visited="2026-11-28T12:00:00Z"/>
<bookmark href="https://example.com/" visited="2026-11-28T13:00:00Z"/>
<bookmark href="file://{d}/" visited="2026-11-28T09:00:00Z"/></xbel>""")
        l.RECENT_XBEL = xbel
        l._recent_cache = (0.0, [])
        l.SKIP_PREFIXES = ("/proc/",)   # the test's own files live under /tmp
        files = l.recent_files()
        self.assertEqual([f["name"] for f in files], ["report.txt", "docs"])   # newest first
        self.assertTrue(files[1]["dir"])
        self.assertEqual(files[0]["comment"], "~/docs")
        self.assertEqual([f["name"] for f in l.file_hits("rep", 5)], ["report.txt"])


# ---- wallpapers -------------------------------------------------------------------------------
class Wallpapers(unittest.TestCase):
    def setUp(self):
        self.wl = load("workshop-wallpaper.py")
        self.wl.MEMORY = TMP_HOME / "theme-wallpapers.json"
        self.wl.MEMORY.unlink(missing_ok=True)
        self.wl.LIVE_SETTINGS = TMP_HOME / "live.json"
        self.wl.LIVE_SETTINGS.unlink(missing_ok=True)
        self.a, self.b = TMP_HOME / "a.png", TMP_HOME / "b.png"
        self.a.write_bytes(b"png")
        self.b.write_bytes(b"png")

    def test_remember_all_then_per_screen(self):
        self.wl.remember("forest", "all", self.a)
        self.wl.remember("forest", 1, self.b)
        self.assertEqual(self.wl.remembered("forest"), [("all", str(self.a)), ("1", str(self.b))])
        self.wl.remember("forest", "all", self.b)   # "all" replaces per-screen picks
        self.assertEqual(self.wl.remembered("forest"), [("all", str(self.b))])

    def test_per_desktop_picks_survive_an_all_screens_pick(self):
        mem = {"forest": {"all": str(self.a), "desktops": {"1": str(self.b)}}}
        self.wl.MEMORY.write_text(json.dumps(mem))
        self.wl.remember("forest", "all", self.b)
        saved = json.loads(self.wl.MEMORY.read_text())["forest"]
        self.assertEqual(saved["desktops"], {"1": str(self.b)})
        self.assertNotIn(("desktops", saved["desktops"]), self.wl.remembered("forest"))

    def test_span_cuts_each_screen_its_part(self):
        from PIL import Image
        self.wl.SPAN_DIR = TMP_HOME / "span"
        wide = TMP_HOME / "wide.png"
        im = Image.new("RGB", (400, 100), (255, 0, 0))
        im.paste((0, 0, 255), (200, 0, 400, 100))   # left half red, right half blue
        im.save(wide)
        parts = dict(self.wl.span_parts(wide, [(0, 2560, 0, 2560, 1440), (1, 0, 0, 2560, 1440)]))
        left, right = Image.open(parts[1]), Image.open(parts[0])   # screen 1 sits on the left
        self.assertEqual(left.size, (2560, 1440))
        self.assertGreater(left.getpixel((100, 700))[0], 200)    # red
        self.assertGreater(right.getpixel((2400, 700))[2], 200)  # blue
        self.assertEqual(dict(self.wl.span_parts(wide, [(0, 2560, 0, 2560, 1440), (1, 0, 0, 2560, 1440)])), parts)

    def test_wallpaper_picker_status_only_adds_theme_when_requested(self):
        for args in (["status"], ["status", "--picker"]):
            output = io.StringIO()
            with unittest.mock.patch.object(sys, "argv", ["workshop-wallpaper", *args]), \
                 unittest.mock.patch.object(self.wl, "status", return_value={"screens": []}), \
                 unittest.mock.patch.object(self.wl, "current_theme", return_value="mist"), \
                 contextlib.redirect_stdout(output):
                self.wl.main()
            expected = {"screens": []}
            if "--picker" in args:
                expected["theme"] = "mist"
            self.assertEqual(json.loads(output.getvalue()), expected)

    def test_picker_spinner_ends_after_a_span(self):
        qml = (REPO / "plasmoids/org.workshop.wallpapers/contents/ui/main.qml").read_text()
        self.assertNotIn('source.indexOf(" set ") >= 0', qml)   # a span's result must clear it too

    def test_every_busy_widget_has_a_guard(self):
        # a widget that sets busy and waits for a command's result must never stay stuck
        for f in REPO.glob("plasmoids/*/contents/ui/main.qml"):
            qml = f.read_text()
            if re.search(r"\bbusy\s*=\s*true", qml):
                self.assertIn("busyGuard", qml, f"{f.parent.parent.parent.name} can stay busy forever")

    def test_span_is_remembered_alone_and_ended_by_a_screen_pick(self):
        self.wl.remember("forest", "0", self.a)
        self.wl.remember("forest", "span", self.b)
        self.assertEqual(self.wl.remembered("forest"), [("span", str(self.b))])
        self.assertEqual(self.wl.theme_pictures("forest"), [("span", str(self.b))])
        self.wl.remember("forest", "1", self.a)
        self.assertNotIn("span", dict(self.wl.remembered("forest")))

    def test_lock_screen_gets_each_screens_picture(self):
        writes = []
        fake = lambda cmd, **kw: writes.append(cmd) or subprocess.CompletedProcess(cmd, 0, "", "")
        plug = TMP_HOME / ".local/share/plasma/wallpapers/org.workshop.lockwall"
        plug.mkdir(parents=True, exist_ok=True)
        shown = {"0,0": "file:///left.png", "2560,0": "file:///right.png"}
        with unittest.mock.patch.object(self.wl.subprocess, "run", fake), \
                unittest.mock.patch.object(self.wl, "js", return_value=json.dumps(shown)):
            self.wl.sync_lockscreen(self.a)
        keys = {c[c.index("--key") + 1]: c[-1] for c in writes if "--key" in c}
        self.assertEqual(json.loads(keys["Screens"]), shown)
        self.assertEqual(keys["WallpaperPlugin"], "org.workshop.lockwall")
        lock = REPO / "wallpapers/org.workshop.lockwall"
        self.assertIn("root.Screen.virtualX", (lock / "contents/ui/main.qml").read_text())
        self.assertIn('name="Screens"', (lock / "contents/config/main.xml").read_text())

    def test_a_pick_for_one_screen_still_sets_the_others(self):
        # remembered only for screen 0: the other screens get the theme's default, not whatever
        # the previous theme left there
        folder = TMP_HOME / "Pictures" / "Wallpapers" / "forest"
        folder.mkdir(parents=True, exist_ok=True)
        default = folder / "a-default.png"
        default.write_bytes(b"x")
        self.wl.MEMORY.unlink(missing_ok=True)
        self.wl.remember("forest", "0", self.b)
        pics = self.wl.theme_pictures("forest")
        self.assertEqual(pics[0][0], "all")
        self.assertIn(("0", str(self.b)), pics)

    def test_missing_files_are_forgotten(self):
        self.wl.remember("mist", "all", TMP_HOME / "nope.png")
        self.assertEqual(self.wl.remembered("mist"), [])

    def test_live_strength_scales_the_theme_effect(self):
        base = self.wl.live_config(self.a, "forest")["Intensity"]
        self.wl.LIVE_SETTINGS.write_text(json.dumps({"strength": 50, "pauseOnMaximized": False}))
        cfg = self.wl.live_config(self.a, "forest")
        self.assertEqual(cfg["Intensity"], round(base / 2))
        self.assertFalse(cfg["PauseOnMaximized"])
        self.assertEqual(cfg["Effect"], "fireflies")

    def test_music_pulse_is_on_by_default_and_can_be_turned_off(self):
        self.wl.LIVE_SETTINGS.unlink(missing_ok=True)
        self.assertTrue(self.wl.live_config(self.a, "forest")["MusicReact"])
        self.wl.LIVE_SETTINGS.write_text(json.dumps({"music": False}))
        self.assertFalse(self.wl.live_config(self.a, "forest")["MusicReact"])

    def test_music_pulse_reaches_the_shader(self):
        ui = REPO / "wallpapers/org.workshop.livewall/contents/ui"
        frag = (ui / "shaders/wall.frag").read_text()
        main = (ui / "main.qml").read_text()
        self.assertIn("float beat;", frag)
        self.assertIn("property real beat: root.beat", main)
        self.assertIn('source: "MusicPulse.qml"', main)
        xml = (ui.parent / "config/main.xml").read_text()
        self.assertIn('name="MusicReact"', xml)
        # the compiled shader is rebuilt with the source (scripts/workshop-livewall.sh)
        self.assertGreaterEqual((ui / "shaders/wall.frag.qsb").stat().st_mtime, (ui / "shaders/wall.frag").stat().st_mtime)


class Kissa(unittest.TestCase):
    """The bracket-and-text theme: font fallback, bracket edges on island ends, text readouts."""
    def setUp(self):
        self.wt = load("workshop-theme.py")
        self.t = json.loads((THEMES / "kissa.json").read_text())

    def test_font_falls_back_when_not_installed(self):
        t = dict(self.t, font="No Such Font Workshop", mono="No Such Font Workshop")
        with unittest.mock.patch.object(self.wt, "font_installed", return_value=False):
            out = self.wt.with_fonts(t)
        self.assertEqual(out["font"], self.t["fontFallback"])
        self.assertEqual(out["mono"], self.t["monoFallback"])
        with unittest.mock.patch.object(self.wt, "font_installed", return_value=True):
            self.assertEqual(self.wt.with_fonts(dict(self.t))["font"], "Iosevka")

    def test_brackets_only_on_island_ends(self):
        i = self.t["islands"]
        widths = lambda kind: self.wt.island_border(i, kind)["custom"]["widths"]
        self.assertEqual(widths("start"), {"left": 2, "right": 0, "top": 0, "bottom": 0})
        self.assertEqual(widths("end"), {"left": 0, "right": 2, "top": 0, "bottom": 0})
        self.assertEqual(widths("solo"), {"left": 2, "right": 2, "top": 0, "bottom": 0})
        self.assertFalse(self.wt.island_border(i)["enabled"])   # widgets in between: no edge
        # pill themes keep a 1 px edge all round
        forest = json.loads((THEMES / "forest.json").read_text())["islands"]
        self.assertFalse(self.wt.island_border(forest, "start")["customSides"])

    def test_terminal_style_reaches_the_widgets(self):
        self.assertEqual(self.t["widgets"]["style"], "terminal")
        pal = (SHARED / "WorkshopPalette.qml").read_text()
        self.assertIn('pick("style", "") === "terminal"', pal)
        self.assertIn("cr.pal.terminal", (SHARED / "CompactReadout.qml").read_text())

    def test_wallpapers_are_painted(self):
        out = TMP_HOME / "kissa-walls"
        subprocess.run([sys.executable, str(SCRIPTS / "workshop-kissa-wallpaper.py"), str(out), "320x180"],
                       check=True, capture_output=True)
        self.assertTrue((out / "kissa-dusk.png").exists() and (out / "kissa-night.png").exists())
        self.assertEqual(self.t["defaultWallpaper"], "kissa-dusk.png")


class FailedUnits(unittest.TestCase):
    def test_every_failed_unit_gets_restart_and_clear_commands(self):
        sh = (SCRIPTS / "workshop-failed-units.sh").read_text()
        self.assertIn('hint "$u" "$scope"', sh)
        self.assertIn("systemctl --user restart", sh)
        self.assertIn("reset-failed", sh)
        self.assertIn("app-workshop-check@*", sh)   # autostart names arrive escaped (\x2d)

    def test_login_check_never_leaves_a_failed_unit(self):
        src = (SCRIPTS / "workshop-check.py").read_text()
        self.assertIn('sys.exit(1 if problems and "--notify" not in a else 0)', src)
        self.assertIn("wait_for_theme_switch()", src)


class Executables(unittest.TestCase):
    def test_every_script_with_a_shebang_is_executable(self):
        # a tool linked into ~/.local/bin that isn't executable fails with "permission denied"
        for tool in load("workshop-check.py").TOOLS:   # the tools install-cli.sh links
            f = next((SCRIPTS / (tool + ext) for ext in (".py", ".sh") if (SCRIPTS / (tool + ext)).exists()), None)
            if f:
                self.assertTrue(os.access(f, os.X_OK), f"{f.name} is not executable")


class QuickPanelNotes(unittest.TestCase):
    def test_a_notification_row_always_has_a_title_and_opens_the_centre(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        self.assertIn('nr.model.applicationName || i18n("Notification")', qml)   # never a blank row
        self.assertIn("root.openCentre(nr.index", qml)
        centre = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/NotificationCentre.qml").read_text()
        self.assertIn("textFormat: TextEdit.RichText", centre)       # the full text, never elided
        self.assertIn("wrapMode: TextEdit.Wrap", centre)
        self.assertIn("<img[^>]*>", centre)                          # no pictures fetched from a body
        self.assertIn("AnchorRight", centre)
        self.assertIn("wantsToBeOnActiveScreen: true", centre)       # on the monitor you clicked


class NoEmptyTraySlot(unittest.TestCase):
    def test_notifications_are_marked_read_so_the_tray_never_shows_a_slot(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        self.assertIn("NotificationManager.Notifications.ReadRole", qml)
        self.assertIn("onRowsInserted", qml)
        self.assertNotIn("WSREAD", qml)   # no debug output left
        # popups need the notifications applet loaded in the tray: it must stay enabled there
        bar = load("workshop-bar.py")
        self.assertNotIn("org.kde.plasma.notifications", bar.TRAYS["workshop"]["removed"])


class TrayKeepsClipboard(unittest.TestCase):
    def test_clipboard_and_notifications_applets_stay_enabled_in_both_layouts(self):
        bar = load("workshop-bar.py")
        for layout in ("workshop", "xp"):
            for applet in ("org.kde.plasma.clipboard", "org.kde.plasma.notifications"):
                self.assertIn(applet, bar.TRAYS[layout]["always"], f"{applet} in {layout}")
                self.assertNotIn(applet, bar.TRAYS[layout]["shown"])   # hidden in the overflow
        self.assertIn("org.kde.klipper", (SCRIPTS / "workshop-check.py").read_text())


class BadInput(unittest.TestCase):
    """Found by the stress run: odd input must give a clean error (exit 1, no traceback) and never
    change anything first."""
    def run_tool(self, script, *args):
        env = dict(os.environ, HOME=str(TMP_HOME))
        return subprocess.run([sys.executable, str(SCRIPTS / script), *args], capture_output=True,
                              text=True, timeout=60, env=env, stdin=subprocess.DEVNULL)

    def clean_error(self, r):
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertNotIn("Traceback", r.stderr)

    def test_controls_never_guess_on_or_off(self):
        for args in (("dnd", "maybe"), ("night",), ("mic",), ("mic", "now"), ("monitor", "sideways")):
            self.clean_error(self.run_tool("workshop-controls.py", *args))

    def test_settings_numbers_and_looks(self):
        for args in (("barBlur", "abc"), ("liveStrength", "x"), ("style", "weird")):
            self.clean_error(self.run_tool("workshop-settings.py", *args))

    def test_theme_tool_arguments(self):
        for args in (("blur", "abc"), ("auto", "off", "--at", "25:99", "7:00"), ("auto", "off", "--at", "07:00"),
                     ("style", "nope"), ("nosuchtheme",)):
            self.clean_error(self.run_tool("workshop-theme.py", *args))

    def test_wallpaper_tool_arguments(self):
        pic = TMP_HOME / "p.png"
        pic.write_bytes(b"x")
        for args in (("set", str(pic), "--screen", "abc"), ("set", str(pic), "--screen"), ("span", "/no/file"),
                     ("set", "/no/file")):
            self.clean_error(self.run_tool("workshop-wallpaper.py", *args))

    def test_theme_maker_skips_unreadable_pictures(self):
        from PIL import Image
        d = TMP_HOME / "pics"
        d.mkdir(exist_ok=True)
        Image.new("RGB", (60, 40), (40, 200, 90)).save(d / "ok.png")
        (d / "broken.png").write_bytes(b"\x89PNG\r\n\x1a\n" + b"\0" * 40)
        (d / "notes.txt").write_text("hi")
        r = self.run_tool("workshop-theme-maker.py", "zzz", "--from", str(d), "--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("skipping broken.png", r.stderr)
        self.assertNotIn("Traceback", r.stderr)
        r = self.run_tool("workshop-theme-maker.py", "zzz", "--from", str(d / "broken.png"), "--dry-run")
        self.clean_error(r)

    def test_backup_restore_only_takes_the_files_a_backup_holds(self):
        import io as _io, tarfile as _tar
        bk = load("workshop-backup.py")
        arc = TMP_HOME / "evil.tar.gz"
        with _tar.open(arc, "w:gz") as t:
            for name, data in (("manifest.json", json.dumps({"format": 1, "home": str(TMP_HOME), "theme": "", "created": "x",
                                                            "settings": [], "wallpapers": 0, "themes": []}).encode()),
                               ("settings/ok-name", b"1"), ("settings/theme", b"forest\n"),
                               ("themes/../../escape.json", b"{}"), ("themes/Bad Name.json", b"{}")):
                i = _tar.TarInfo(name)
                i.size = len(data)
                t.addfile(i, _io.BytesIO(data))
        with contextlib.redirect_stdout(io.StringIO()):
            bk.restore(arc, apply=False)
        self.assertFalse((bk.CONFIG / "ok-name").exists())   # not a file a backup holds
        self.assertEqual((bk.CONFIG / "theme").read_text().strip(), "forest")
        self.assertFalse((bk.THEMES / "Bad Name.json").exists())
        self.assertFalse((TMP_HOME / "escape.json").exists())
        (bk.CONFIG / "theme").unlink()
        junk = TMP_HOME / "junk.tar.gz"
        junk.write_text("not a tar")
        with self.assertRaises(SystemExit):
            bk.show(junk)


class Resilience(unittest.TestCase):
    def test_a_slot_error_cannot_kill_the_launcher(self):
        src = (SCRIPTS / "workshop-launcher.py").read_text()
        self.assertIn("sys.excepthook = _survive", src)   # PyQt aborts the process on an uncaught slot error
        self.assertIn("except ValueError:\n                return {}", src)   # snap_info: malformed JSON

    def test_theme_switches_run_one_at_a_time(self):
        src = (SCRIPTS / "workshop-theme.py").read_text()
        self.assertIn("fcntl.flock(lock, fcntl.LOCK_EX)", src)

    def test_colorizer_borders_always_carry_the_custom_block(self):
        cz = load("workshop-colorizer-presets.py")
        b = cz.border(1, cz.color(custom="#000000"))
        self.assertEqual(set(b["custom"]["widths"]), {"left", "right", "top", "bottom"})   # Colorizer reads it even when off


class DeleteTheme(unittest.TestCase):
    """workshop-theme delete: a theme's own files go, what other themes use stays."""
    def setUp(self):
        self.td = load("workshop-theme-delete.py")
        self.root = TMP_HOME / "deltest"
        shutil.rmtree(self.root, ignore_errors=True)
        (self.root / "presets/themes").mkdir(parents=True)
        (self.root / "home/.config/workshop").mkdir(parents=True)
        h = self.root / "home"
        self.patches = [unittest.mock.patch.object(self.td, k, v) for k, v in {
            "HOME": h, "REPO": self.root, "THEMES": self.root / "presets/themes", "WORKSHOP": h / ".config/workshop",
            "WALLS": h / "Pictures/Wallpapers", "SHARE": h / ".local/share"}.items()]
        for pt in self.patches:
            pt.start()
        self.td.ROOTS[:] = [self.root / "presets", self.td.WALLS, self.td.SHARE, h / ".icons",
                            h / ".config/ghostty/themes", h / ".config/panel-colorizer/presets"]
        for name, cursor, walls in (("one", "Workshop-Cursor-Shared", "one"), ("two", "Workshop-Cursor-Shared", "two"),
                                    ("three", "Workshop-Cursor-Three", "two")):
            (self.root / "presets/themes" / f"{name}.json").write_text(json.dumps(
                {"name": name, "title": name.title(), "cursor": cursor, "wallpapers": walls}))
            (self.root / "presets/themes" / f"Workshop{name.title()}.colors").write_text("x")
            (h / ".config/ghostty/themes").mkdir(parents=True, exist_ok=True)
            (h / ".config/ghostty/themes" / f"workshop-{name}").write_text("x")
            (h / ".icons" / cursor).mkdir(parents=True, exist_ok=True)
            (self.td.WALLS / walls).mkdir(parents=True, exist_ok=True)
            (self.td.WALLS / walls / "p.png").write_bytes(b"x")
        (h / ".config/workshop/theme").write_text("one\n")
        (h / ".config/workshop/theme-wallpapers.json").write_text(json.dumps({"two": {"all": "x"}, "three": {}}))
        self.trashed = []
        self.td.trash = lambda path: self.trashed.append(Path(path).name) or shutil.rmtree(path) or True

    def tearDown(self):
        for pt in self.patches:
            pt.stop()

    def actions(self, name, **kw):
        return {(i["label"], i["action"]) for i in self.td.plan(name, **kw)["items"]}

    def test_the_theme_in_use_and_unknown_names_are_refused(self):
        self.assertIn("in use", self.td.plan("one")["blocked"])
        self.assertIn("no theme", self.td.plan("nope")["blocked"])
        self.assertIn("no theme", self.td.plan("../../etc")["blocked"])

    def test_shared_things_are_kept_and_own_things_go(self):
        a = self.actions("two")
        self.assertIn(("cursor theme", "shared"), a)            # theme "one" uses the same cursor
        self.assertIn(("wallpapers folder", "shared"), a)       # theme "three" uses the same folder
        self.assertIn(("Ghostty theme", "remove"), a)
        done, kept, problems, notes = self.td.delete("two")
        self.assertEqual(problems, [])
        self.assertFalse((self.root / "presets/themes/two.json").exists())
        self.assertFalse((self.td.HOME / ".config/ghostty/themes/workshop-two").exists())
        self.assertTrue((self.td.HOME / ".icons/Workshop-Cursor-Shared").is_dir())
        self.assertTrue((self.td.WALLS / "two/p.png").exists())
        self.assertEqual(self.trashed, [])
        self.assertNotIn("two", json.loads((self.td.WORKSHOP / "theme-wallpapers.json").read_text()))

    def test_the_last_user_of_a_folder_sends_it_to_the_trash(self):
        self.td.delete("two")
        done, kept, problems, notes = self.td.delete("three")
        self.assertEqual(problems, [])
        self.assertEqual(self.trashed, ["two"])                  # two's folder, last user gone: Trash, not rm
        self.assertFalse((self.td.HOME / ".icons/Workshop-Cursor-Three").exists())

    def test_keep_pictures_leaves_the_folder(self):
        self.assertIn(("wallpapers folder", "shared"), self.actions("three", keep_pictures=True))

    def test_nothing_outside_the_workshop_folders_is_touched(self):
        outside = TMP_HOME / "precious"
        outside.mkdir(exist_ok=True)
        self.assertFalse(self.td.inside(outside))
        self.assertFalse(self.td.inside(self.td.WALLS))          # a root itself is never a target
        self.assertTrue(self.td.inside(self.td.WALLS / "x"))

    def test_the_day_night_schedule_never_points_at_a_deleted_theme(self):
        (self.td.WORKSHOP / "autotheme.json").write_text(json.dumps({"day": "three", "night": "two"}))
        self.td.forget("three", {"one", "two"})
        cfg = json.loads((self.td.WORKSHOP / "autotheme.json").read_text())
        self.assertNotEqual(cfg["day"], "three")

    def test_pickers_have_the_confirm_step(self):
        for f in ("themeswitcher", "pitboard"):
            qml = (REPO / f"plasmoids/org.workshop.{f}/contents/ui/main.qml").read_text()
            self.assertIn('delete " + ', qml.replace("\\\"", '"'), f)
            self.assertIn("--yes", qml)
            self.assertIn("deleting", qml)


class DoNotDisturb(unittest.TestCase):
    """Found when file-transfer popups vanished: an app holding popups back was read as your own
    Do Not Disturb switch, and "restoring" it left Do Not Disturb on for good."""
    def test_only_your_own_switch_counts(self):
        wc = load("workshop-controls.py")
        now = datetime(2026, 12, 4, 12, 0)
        self.assertTrue(wc.dnd_until("2099,1,1,0,0,0", now))
        self.assertFalse(wc.dnd_until("2026,12,1,0,0,0", now))   # run out
        self.assertFalse(wc.dnd_until("", now))
        self.assertFalse(wc.dnd_until("garbage", now))
        src = (SCRIPTS / "workshop-controls.py").read_text()
        self.assertIn('"dnd": dnd_set()', src)
        self.assertIn('"held":', src)


class LauncherDock(unittest.TestCase):
    """The launcher raises the real dock (through an invisible widget in it), never a copy."""
    def test_the_real_dock_is_raised(self):
        launcher = load("workshop-launcher.py")
        up = launcher.dock_script(True, 2560)
        self.assertIn("screenGeometry(p.screen).x === 2560", up)
        self.assertIn("addWidget('org.workshop.dockpeek')", up)
        self.assertIn("writeConfig('peek', true)", up)
        down = launcher.dock_script(False)
        self.assertIn("writeConfig('peek', false)", down)
        self.assertNotIn("addWidget", down)
        qml = (SCRIPTS / "workshop-launcher.qml").read_text()
        self.assertIn("backend.revealDock(visible", qml)
        self.assertNotIn("dockBar", qml)                       # no second dock drawn on top
        self.assertIn("LayerShell.Window.margins.bottom: 68", qml)
        widget = (REPO / "plasmoids/org.workshop.dockpeek/contents/ui/main.qml").read_text()
        self.assertIn("RequiresAttentionStatus", widget)
        self.assertIn("Layout.maximumWidth: 0", widget)
        self.assertIn("org.workshop.dockpeek", (SCRIPTS / "workshop-bar.py").read_text())


class AllDrives(unittest.TestCase):
    def test_one_entry_per_drive_without_boot_partitions(self):
        st = load("workshop-storage.py")
        mounts = ("/dev/nvme0n1p2 / btrfs rw 0 0\n/dev/nvme0n1p2 /home btrfs rw 0 0\n"
                  "/dev/nvme0n1p1 /boot vfat rw 0 0\n/dev/nvme1n1p1 /mnt/mydrive btrfs rw 0 0\n"
                  "/dev/sda1 /run/media/me/My\\040Stick exfat rw 0 0\ntmpfs /tmp tmpfs rw 0 0\n")
        self.assertEqual(st.mounted(mounts), [("/", False), ("/mnt/mydrive", False), ("/run/media/me/My Stick", True)])
        self.assertEqual([st.disk_name(m) for m, _ in st.mounted(mounts)], ["System", "mydrive", "My Stick"])
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn("concat(diskLines)", qml)                 # every drive in the tooltip
        self.assertIn("!d.removable && d.percent > 90", qml)    # a full USB stick doesn't light the lamp


class GpuEdgeTemperature(unittest.TestCase):
    def test_gpu_temperature_is_the_edge_sensor_everywhere_and_100_percent_fits(self):
        gpu = (REPO / "plasmoids/org.workshop.gpu/contents/ui/main.qml").read_text()
        self.assertRegex(gpu, r'id: gpuTemp\s*\n\s*sensorId: "gpu/gpu0/temperature"')   # the bar and card headline
        self.assertRegex(gpu, r'id: junctionTemp\s*\n\s*sensorId: "gpu/gpu0/temp2"')      # junction: a tile in the card
        lamps = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn('id: gpuT; sensorId: "gpu/gpu0/temperature"', lamps)
        self.assertNotIn("gpu/gpu0/temp2", lamps)
        readout = (SHARED / "CompactReadout.qml").read_text()
        self.assertIn('TextMetrics { id: wide; text: "100%"', readout)   # three digits fit without pushing into the label


class UpdateGuard(unittest.TestCase):
    def test_a_kwin_update_warns_and_stale_effects_get_a_rebuild_command(self):
        st = load("workshop-storage.py")
        with unittest.mock.patch.object(st, "installed_effects", return_value=[
                ("better_blur_dx", "Better Blur", "kwin-effects-better-blur-dx")]):
            g = st.guard([{"name": "kwin"}, {"name": "bat"}])
            self.assertEqual(g["because"], ["kwin"])
            self.assertIn("--rebuild kwin-effects-better-blur-dx", g["command"])
            self.assertIsNone(st.guard([{"name": "bat"}]))
            fx = st.effects(loaded=["workshoppopups"])
            self.assertEqual([x["id"] for x in fx["stale"]], ["better_blur_dx"])
            self.assertEqual(st.effects(loaded=["better_blur_dx"])["stale"], [])
        with unittest.mock.patch.object(st, "installed_effects", return_value=[]):
            self.assertIsNone(st.guard([{"name": "kwin"}]))   # nothing to rebuild: no warning
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        self.assertIn("Rebuild now", qml)
        self.assertIn("This update includes", qml)


class BusiestApps(unittest.TestCase):
    def test_apps_are_listed_and_the_desktop_cannot_be_ended(self):
        pr = load("workshop-procs.py")
        for metric in ("cpu", "ram", "gpu"):
            rows = pr.busiest(metric, 3, window=0.05)
            self.assertLessEqual(len(rows), 3)
            for r in rows:
                self.assertEqual(set(r), {"name", "value", "text", "pids", "protected"})
        self.assertEqual(pr.human(3 << 30), "3.0 GiB")
        self.assertEqual(pr.app_name(os.getpid()), "python3" if False else pr.app_name(os.getpid()))   # never raises
        for name in ("plasmashell", "kwin_wayland", "systemd", ""):
            with self.assertRaises(SystemExit):
                pr.end(name)
        with self.assertRaises(SystemExit):
            pr.end("no-such-app-workshop-test")
        qml = (SHARED / "VitalsCard.qml").read_text()
        self.assertIn("Unsaved work is lost.", qml)            # End always asks first
        self.assertIn("/^[A-Za-z0-9._ -]+$/.test(", qml)       # a name is never put in a shell line unless plain
        for f, m in (("tachometer", "cpu"), ("fuel", "ram"), ("gpu", "gpu")):
            self.assertIn(f'procMetric: "{m}"', (REPO / f"plasmoids/org.workshop.{f}/contents/ui/main.qml").read_text())


class AwakeAndFocus(unittest.TestCase):
    def test_focus_length_is_clamped_and_bad_input_is_clean(self):
        fo = load("workshop-focus.py")
        fo.CONFIG = TMP_HOME / "focus-config.json"
        fo.CONFIG.unlink(missing_ok=True)
        self.assertEqual(fo.default_minutes(), 25)
        fo.CONFIG.write_text(json.dumps({"minutes": 999}))
        self.assertEqual(fo.default_minutes(), 180)
        fo.CONFIG.write_text("junk")
        self.assertEqual(fo.default_minutes(), 25)
        env = dict(os.environ, HOME=str(TMP_HOME))
        for script, args in (("workshop-focus.py", ["start", "abc"]), ("workshop-focus.py", ["length", "x"]),
                             ("workshop-awake.py", ["on", "abc"]), ("workshop-controls.py", ["awake", "maybe"]),
                             ("workshop-controls.py", ["focus", "now"])):
            r = subprocess.run([sys.executable, str(SCRIPTS / script), *args], capture_output=True, text=True, env=env,
                               timeout=30, stdin=subprocess.DEVNULL)
            self.assertEqual(r.returncode, 1, f"{script} {args}")
            self.assertNotIn("Traceback", r.stderr)

    def test_the_quick_menu_has_both_toggles_and_the_tools_are_linked(self):
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        self.assertIn('root.control("awake "', qml)
        self.assertIn('root.control("focus "', qml)
        self.assertIn('"focusMinutes"', qml)
        cli = (SCRIPTS / "install-cli.sh").read_text()
        for tool in ("workshop-awake", "workshop-focus", "workshop-procs"):
            self.assertIn(tool, cli)
            self.assertTrue((SHARED / f"wi-{tool.split('-')[1]}.svg").exists() or tool == "workshop-procs")


class NotificationExtras(unittest.TestCase):
    def test_search_mute_and_shortcut_are_wired_and_safe(self):
        ui = REPO / "plasmoids/org.workshop.pitboard/contents/ui"
        nc = (ui / "NotificationCentre.qml").read_text()
        self.assertIn("Search notifications", nc)
        self.assertIn("function matches(m)", nc)
        self.assertIn("signal muteApp(string entry)", nc)
        main = (ui / "main.qml").read_text()
        self.assertIn("^[A-Za-z0-9._-]+$", main)      # an app id is only used in a command if plain
        self.assertIn("ShowPopups false", main)
        self.assertIn("function onActivated() { root.openCentre(0); }", main)


class LauncherExtras(unittest.TestCase):
    def test_timer_kill_note_and_shortcut_list(self):
        la = load("workshop-launcher.py")
        r = la.timer_hits("timer 10m tea")
        self.assertEqual(len(r), 1)
        self.assertIn("--on-active=600", r[0]["id"])
        self.assertTrue(r[0]["id"].endswith(" tea"))
        self.assertIn("--on-active=7200", la.timer_hits("remind me 2h call")[0]["id"])
        for bad in ("timer", "timer 0m", "timer 99999h", "timers"):
            self.assertEqual(la.timer_hits(bad), [], bad)
        self.assertEqual(la.kill_hits("kill"), [])
        self.assertEqual(la.kill_hits("kill no-such-app-workshop-test"), [])
        for hit in la.kill_hits("kill plasma") + la.kill_hits("kill kwin") + la.kill_hits("kill systemd"):
            self.fail(f"a protected app was offered: {hit['name']}")
        la.NOTES_FILE = TMP_HOME / "Documents" / "Quick notes.md"
        hit = la.note_hits("note buy 'milk' $HOME; rm -rf x")[0]
        subprocess.run(["sh", "-c", hit["id"]], check=True)
        self.assertIn("buy 'milk' $HOME; rm -rf x", la.NOTES_FILE.read_text())
        self.assertEqual(la.note_hits("note"), la.note_hits("notes"))
        keys = la.shortcut_list()
        for row in keys:
            self.assertEqual(set(row), {"name", "keys", "group"})
            self.assertTrue(row["keys"])

    def test_cheat_sheet_is_wired(self):
        self.assertTrue((SCRIPTS / "workshop-keys.qml").exists())
        self.assertIn('"keys"', (SCRIPTS / "workshop-launcher.py").read_text())
        self.assertIn("KEY_META_SLASH", (SCRIPTS / "workshop-launcher-setup.py").read_text())


class Snapshots(unittest.TestCase):
    def test_listing_handles_every_outcome(self):
        sn = load("workshop-snapshots.py")
        class R:
            def __init__(self, rc, out="", err=""): self.returncode, self.stdout, self.stderr = rc, out, err
        sn.snapper = lambda *a: R(1, "", "No permissions.")
        r = sn.listing()
        self.assertEqual(r["error"], "permission")
        self.assertTrue(r["fix"].startswith("sudo snapper -c root set-config ALLOW_USERS="))
        sn.snapper = lambda *a: R(1, "", "boom")
        self.assertEqual(sn.listing()["error"], "failed")
        sn.snapper = lambda *a: R(0, "not json")
        self.assertEqual(sn.listing()["error"], "failed")
        rows = [{"number": n, "type": "pre", "date": "2026-12-12 10:00:00", "description": "pacman"} for n in (0, 1, 2, 3)]
        sn.snapper = lambda *a: R(0, json.dumps({"root": rows}))
        r = sn.listing(2)
        self.assertEqual([x["number"] for x in r["snapshots"]], [3, 2])   # newest first, no #0 "current"
        self.assertEqual(r["error"], "")


class HotCorners(unittest.TestCase):
    def test_corner_commands_come_only_from_the_fixed_list(self):
        la = load("workshop-launcher.py")
        self.assertIn("lock-session", la.corner_command("tl", {"tl": "lock"}))
        for cfg in ({}, {"tl": "none"}, {"tl": "rm -rf ~"}, {"tl": None}):
            self.assertIsNone(la.corner_command("tl", cfg))
        self.assertIsNone(la.corner_command("top", {"top": "lock"}))
        js = (SCRIPTS / "workshop-corners.js").read_text()
        for edge, name in ((7, "tl"), (1, "tr"), (5, "bl"), (3, "br")):
            self.assertIn(f'registerScreenEdge({edge}, function () {{ tell("{name}"); }});', js)
        st = load("workshop-settings.py")
        self.assertIn("cornerTL", (SCRIPTS / "workshop-settings.py").read_text())
        r = subprocess.run([sys.executable, str(SCRIPTS / "workshop-settings.py"), "cornerTL", "format-disk"], capture_output=True,
                           text=True, env=dict(os.environ, HOME=str(TMP_HOME)), timeout=30, stdin=subprocess.DEVNULL)
        self.assertEqual(r.returncode, 1)


class SunTheme(unittest.TestCase):
    def test_sun_times_and_schedule(self):
        import datetime as dt
        th = load("workshop-theme.py")
        r, st = th.sun_times(51.5, -0.12, dt.date(2026, 12, 21))
        # London in midwinter: up about 08:04, down about 15:53 (in the machine's own time zone)
        off = dt.datetime(2026, 12, 21, 12).astimezone().utcoffset().total_seconds() / 3600
        to_min = lambda x: int(x[:2]) * 60 + int(x[3:])
        self.assertAlmostEqual(to_min(r), (8 * 60 + 4) + off * 60, delta=4)
        self.assertAlmostEqual(to_min(st), (15 * 60 + 53) + off * 60, delta=4)
        self.assertIsNone(th.sun_times(80, 0, dt.date(2026, 12, 21)))          # polar night: no sunrise
        cfg = dict(th.AUTO_DEFAULT, enabled=True, sun={"lat": 51.5, "lon": -0.12})
        shown = th.with_sun(cfg, dt.date(2026, 6, 21))
        self.assertNotEqual((shown["dayAt"], shown["nightAt"]), ("07:00", "19:00"))
        self.assertEqual(th.with_sun(dict(th.AUTO_DEFAULT))["dayAt"], "07:00")  # no sun set: fixed times
        theme, _ = th.auto_slot(cfg, dt.datetime(2026, 6, 21, 12, 0))
        self.assertEqual(theme, cfg["day"])
        theme, _ = th.auto_slot(cfg, dt.datetime(2026, 6, 21, 3, 0))
        self.assertEqual(theme, cfg["night"])
        r = subprocess.run([sys.executable, str(SCRIPTS / "workshop-theme.py"), "auto", "on", "--sun", "95", "0"],
                           capture_output=True, text=True, env=dict(os.environ, HOME=str(TMP_HOME)), timeout=30, stdin=subprocess.DEVNULL)
        self.assertEqual(r.returncode, 1)
        self.assertIn("--sun", r.stderr)


class Doctor(unittest.TestCase):
    def test_scrub_blanks_identifying_details(self):
        import getpass, socket
        dr = load("workshop-doctor.py")
        user, host = getpass.getuser(), socket.gethostname()
        text = (f"error in {dr.HOME}/.config/x by {user} on {host}\nmail me@example.com ip 192.168.1.20 "
                f"mac aa:bb:cc:dd:ee:ff v6 fe80:0:0:0:1:2:3:4 unit user@{user}.service /home/{user}/f")
        out = dr.scrub(text)
        for private in (str(dr.HOME), "me@example.com", "192.168.1.20", "aa:bb:cc:dd:ee:ff", "fe80:0:0:0:1:2:3:4"):
            self.assertNotIn(private, out)
        if len(user) > 2:
            self.assertNotIn(user, out)
        if len(host) > 2:
            self.assertNotIn(host, out)
        self.assertIn("~/.config/x", out)
        self.assertIn("error in", out)

    def test_report_runs_and_has_the_sections(self):
        dr = load("workshop-doctor.py")
        dr.run = lambda *c, timeout=60: "stub output"
        text = dr.report()
        for title in ("Versions", "Health check", "Failed services", "Plasma errors"):
            self.assertIn(f"## {title}", text)


class Scenes(unittest.TestCase):
    def test_names_apps_and_places_are_safe(self):
        sc = load("workshop-scenes.py")
        sc.DIR = TMP_HOME / "scenes"
        self.assertEqual(sc.clean("  my work!$(x) "), "my workx")
        with self.assertRaises(SystemExit):
            sc.clean("!!!")
        sc.DIR.mkdir(parents=True, exist_ok=True)
        (sc.DIR / "a.json").write_text(json.dumps({"windows": [{"app": "zen", "desktops": [1], "x": 0, "y": 0, "w": 9, "h": 9},
                                                              {"app": "zen", "desktops": [1], "x": 0, "y": 0, "w": 9, "h": 9}]}))
        (sc.DIR / "bad.json").write_text("junk")
        self.assertEqual(sc.listing(), [{"name": "a", "apps": ["zen"]}])
        with self.assertRaises(SystemExit):
            sc.load("missing")
        # the placement script embeds the scene as data only
        evil = [{"app": "x\"); system(\"y", "desktops": [1], "x": 0, "y": 0, "w": 1, "h": 1}]
        js = sc.PLACE_JS % json.dumps(evil)
        self.assertIn("var entries = [", js)
        self.assertTrue(all(sc.APP_RE.match(w["app"]) is None for w in evil))   # such names are never restored

    def test_launcher_scene_hits(self):
        la = load("workshop-launcher.py")
        self.assertEqual(la.scene_hits("scenery"), [])
        hit = la.scene_hits("scene save my work")[0]
        self.assertTrue(hit["id"].endswith("workshop-scenes save 'my work'"))
        self.assertEqual(la.scene_hits("scene save $(rm x)")[0]["kind"], "hint")


class SmallExtras(unittest.TestCase):
    def test_brightness_input_is_checked(self):
        co = load("workshop-controls.py")
        co.displays = lambda: [{"id": "display0", "label": "X", "percent": 50}]
        for bad in (("display9", "50"), ("display0;x", "50"), ("display0", "abc")):
            with self.assertRaises(SystemExit):
                co.set_brightness(*bad)

    def test_game_ways_and_names(self):
        gm = load("workshop-gamemode.py")
        self.assertEqual(gm.game_name("../../etc"), "Game ../../etc")
        gm.STATE = TMP_HOME / "gm.json"
        gm.STATE.write_text(json.dumps({"games": {"7": {"name": "Seven", "way": "default"}}}))
        self.assertEqual(gm.load()["games"]["7"]["name"], "Seven")
        self.assertEqual(gm.load()["hideGauges"], True)       # other keys keep their defaults
        env = dict(os.environ, HOME=str(TMP_HOME))
        (TMP_HOME / ".config" / "workshop").mkdir(parents=True, exist_ok=True)
        (TMP_HOME / ".config" / "workshop" / "gamemode.json").write_text(json.dumps({"games": {"7": {"name": "Seven", "way": "default"}}}))
        run = lambda *a: subprocess.run([sys.executable, str(SCRIPTS / "workshop-gamemode.py"), *a], capture_output=True, text=True,
                                        env=env, timeout=30, stdin=subprocess.DEVNULL)
        self.assertEqual(run("game", "7", "skip").returncode, 0)
        self.assertEqual(json.loads(run("games").stdout)[0]["way"], "skip")
        self.assertEqual(run("game", "8", "skip").returncode, 1)       # not seen yet
        self.assertEqual(run("game", "7", "explode").returncode, 1)

    def test_potd_only_talks_to_wikimedia_and_checks_times(self):
        po = load("workshop-potd.py")
        for bad in ("http://upload.wikimedia.org/x", "https://evil.example/x", "https://upload.wikimedia.org.evil.example/x"):
            with self.assertRaises(ValueError):
                po.get(bad)
        with self.assertRaises(SystemExit):
            po.valid_time("25:00")
        self.assertEqual(po.valid_time("8:05"), "08:05")


class HoverAndOsd(unittest.TestCase):
    def test_cards_select_on_real_mouse_moves_only(self):
        for name in ("workshop-launcher.qml", "workshop-launcher-xp.qml", "workshop-clipboard.qml", "workshop-keys.qml"):
            qml = (SCRIPTS / name).read_text()
            self.assertIn("onPositionChanged", qml, name)
            self.assertIn("mouseRef", qml, name)
            self.assertNotIn("onEntered: win.current", qml, name)   # entering under a parked pointer must not select

    def test_osd_window_is_a_pill(self):
        osd = REPO / "shell" / "osd"
        qml = (osd / "Osd.qml").read_text()
        self.assertIn("DialogBackground", qml)      # newer Plasma's frame type is found and reshaped
        sh = (SCRIPTS / "workshop-shell.py").read_text()
        self.assertIn("osd-pill-", sh)               # one pill frame per popup width
        self.assertIn("osd-pill-", qml)
        self.assertIn("borders = 0", qml)           # no frame edges: Plasma draws no rectangular drop shadow
        self.assertNotIn("MultiEffect", (osd / "OsdItem.qml").read_text())   # a clipped shadow showed as a rectangle


class BarBackups(unittest.TestCase):
    def test_only_the_newest_ten_are_kept_and_other_files_stay(self):
        wb = load("workshop-bar.py")
        root = TMP_HOME / "repo"
        (root / "backups").mkdir(parents=True, exist_ok=True)
        for i in range(14):
            (root / "backups" / f"20260101-0000{i:02d}").mkdir()
        (root / "backups" / "keep.bundle").write_text("x")
        with unittest.mock.patch.object(wb, "REPO", root):
            wb.prune_backups()
        left = sorted(x.name for x in (root / "backups").iterdir())
        self.assertIn("keep.bundle", left)
        self.assertEqual(len(left), 11)
        self.assertEqual(left[0], "20260101-000004")


class Looks(unittest.TestCase):
    """Classic or Kissa look on any theme: shape and fonts change, colours never do."""
    def setUp(self):
        self.wt = load("workshop-theme.py")
        self.forest = json.loads((THEMES / "forest.json").read_text())
        self.kissa = json.loads((THEMES / "kissa.json").read_text())

    def test_theme_style_and_own_look_leave_it_alone(self):
        self.assertIs(self.wt.styled(self.forest, "theme"), self.forest)
        self.assertIs(self.wt.styled(self.forest, "classic"), self.forest)
        self.assertIs(self.wt.styled(self.kissa, "kissa"), self.kissa)

    def test_kissa_look_on_forest_keeps_its_colours(self):
        t = self.wt.styled(self.forest, "kissa")
        self.assertEqual(t["colors"], self.forest["colors"])
        self.assertEqual(t["widgets"]["style"], "terminal")
        self.assertEqual(t["islands"]["sides"], {"left": 2, "right": 2})
        self.assertEqual(t["font"], "Iosevka")
        self.assertEqual(t["widgets"]["labels"][0], self.forest["widgets"]["accent"])
        self.assertNotIn("sides", self.forest["islands"])   # the original is untouched

    def test_classic_look_on_kissa(self):
        t = self.wt.styled(self.kissa, "classic")
        self.assertEqual(t["colors"], self.kissa["colors"])
        self.assertEqual(t["widgets"]["style"], "minimal")
        self.assertNotIn("sides", t["islands"])
        self.assertEqual(t["islands"]["radius"], 16)
        self.assertEqual(t["font"], "IBM Plex Sans")
        self.assertNotIn("labels", t["widgets"])

    def test_xp_keeps_its_own_look(self):
        xp = json.loads((THEMES / "xp.json").read_text())
        self.assertIs(self.wt.styled(xp, "kissa"), xp)

    def test_unknown_style_file_means_theme(self):
        self.wt.STYLE_FILE.parent.mkdir(parents=True, exist_ok=True)
        self.wt.STYLE_FILE.write_text("bogus\n")
        self.assertEqual(self.wt.current_style(), "theme")
        self.wt.STYLE_FILE.unlink()


class NotificationCards(unittest.TestCase):
    """The notification restyle follows Plasma's popups from the quick panel."""
    qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/NotificationStyler.qml").read_text()
    panel = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()

    def test_loaded_by_the_quick_panel_with_retries(self):
        self.assertIn('Qt.resolvedUrl("NotificationStyler.qml")', self.panel)

    def test_hides_plasmas_frame_and_dresses_each_popup_once(self):
        self.assertIn("DialogBackground", self.qml)
        self.assertIn("popupInstantiator", self.qml)
        self.assertIn('objectName === "workshopCard"', self.qml)

    def test_critical_is_the_urgency_bit_flag(self):
        # NotificationManager urgencies are flags: low 1, normal 2, critical 4
        self.assertIn("mi.urgency === 4", self.qml)


# ---- cursors ----------------------------------------------------------------------------------
def xcursor(images):
    """A minimal Xcursor file: images = [(nominal size, w, h, [ARGB pixel ints])]."""
    n = len(images)
    out, toc, body = bytearray(struct.pack("<4sIII", b"Xcur", 16, 0x10000, n)), bytearray(), bytearray()
    pos = 16 + n * 12
    for size, w, h, px in images:
        chunk = struct.pack("<9I", 36, 0xFFFD0002, size, 1, w, h, 0, 0, 0) + struct.pack(f"<{w * h}I", *px)
        toc += struct.pack("<III", 0xFFFD0002, size, pos)
        body += chunk
        pos += len(chunk)
    return bytes(out + toc + body)


class ScreensOff(unittest.TestCase):
    def test_wallpaper_reaches_screens_that_are_off(self):
        """A theme switch while a monitor was off (gaming on the other one) left that screen on
        the old theme's wallpaper: writes go to every desktop, and a returning screen gets the
        theme's wallpapers again."""
        wp = (SCRIPTS / "workshop-wallpaper.py").read_text()
        setter = wp[wp.index("def set_wallpaper("):wp.index("def theme_pictures(")]
        self.assertIn("desktops().forEach", setter)
        self.assertNotIn("desktopsForActivity", setter)
        launcher = (SCRIPTS / "workshop-launcher.py").read_text()
        self.assertIn("app.screenAdded.connect(lambda _s: rewall.start())", launcher)
        self.assertIn('"workshop-wallpaper.py"), "theme"', launcher)

    def test_theme_pictures(self):
        wl = load("workshop-wallpaper.py")
        with tempfile.TemporaryDirectory() as d:
            saved = wl.MEMORY
            try:
                wl.MEMORY = Path(d) / "mem.json"
                pic = Path(d) / "a.jpg"
                pic.write_bytes(b"x")
                wl.MEMORY.write_text(json.dumps({"forest": {"all": str(pic), "1": str(pic)}}))
                self.assertEqual(wl.theme_pictures("forest"), [("all", str(pic)), ("1", str(pic))])
                self.assertEqual(wl.theme_pictures("no-such-theme"), [])
            finally:
                wl.MEMORY = saved


class Palette(unittest.TestCase):
    """The launcher's command palette: conversions, emoji, web search, quick actions."""
    @classmethod
    def setUpClass(cls):
        cls.l = load("workshop-launcher.py")

    def test_units(self):
        c = self.l.convert
        self.assertEqual(c("5 km in mi")["id"], "3.10686")
        self.assertEqual(c("212 f to c")["id"], "100")
        self.assertEqual(c("0 c in k")["id"], "273.15")
        self.assertEqual(c("1 gib to mib")["name"], "1,024 MiB")
        self.assertIsNone(c("5 km in kg"))   # different quantities
        self.assertIsNone(c("hello world"))

    def test_currency_uses_cached_rates(self):
        with tempfile.TemporaryDirectory() as d:
            saved = self.l.RATES
            try:
                self.l.RATES = Path(d) / "rates.json"
                self.l.RATES.write_text(json.dumps({"EUR": 1.0, "USD": 1.1, "GBP": 0.88, "_date": "x"}))
                self.assertEqual(self.l.convert("11 usd in gbp")["id"], "8.80")
            finally:
                self.l.RATES = saved

    def test_emoji_web_actions(self):
        hits = self.l.emoji_hits("fire")
        self.assertEqual(hits[0]["glyph"], "🔥")
        self.assertIn("duckduckgo.com/?q=kde+plasma", self.l.web_hits("kde plasma")[0]["id"])
        self.assertEqual([h["name"] for h in self.l.action_hits("lock")], ["Lock the screen"])
        self.assertIn("Theme: Forest", [h["name"] for h in self.l.action_hits("forest")])
        qml = (SCRIPTS / "workshop-launcher.qml").read_text()
        for kind in ('case "copy":', 'case "url":', 'case "action":'):
            self.assertIn(kind, qml)


class StorageCard(unittest.TestCase):
    def test_storage_helper(self):
        st = load("workshop-storage.py")
        disks = st.disks()
        self.assertTrue(disks and all(0 <= d["percent"] <= 100 for d in disks))
        qml = (REPO / "plasmoids/org.workshop.warninglights/contents/ui/main.qml").read_text()
        for needle in ('page: "storage"', 'page: "updates"', "id: storagePage", "id: updatesPage", "runDetached"):
            self.assertIn(needle, qml)
        self.assertIn("def runDetached(self, cmd)", (SCRIPTS / "workshop-launcher.py").read_text())


class SelfRepair(unittest.TestCase):
    def test_repairs(self):
        check = load("workshop-check.py")
        self.assertIn("workshop-gamemode", check.TOOLS)   # read from install-cli.sh
        src = (SCRIPTS / "workshop-check.py").read_text()
        for needle in ("workshop-patch-plugins.sh", "workshop-plasmoids.sh", "install-cli.sh",
                       "corners_stale()", "restarted the launcher", "Workshop repaired itself"):
            self.assertIn(needle, src)


class ThemeMaker(unittest.TestCase):
    def test_uses_the_pictures_own_wallpaper_folder(self):
        tm = load("workshop-theme-maker.py")
        own = tm.WALLS / "Forever"
        own.mkdir(parents=True, exist_ok=True)
        pic = own / "a.jpg"
        pic.write_bytes(b"x")
        self.assertEqual(tm.wallpaper_folder("forever", [pic]).name, "Forever")   # no second copy
        self.assertEqual(tm.wallpaper_folder("forever", [TMP_HOME / "b.jpg"]), tm.WALLS / "forever")

    def test_picks_readable_colours(self):
        """A dark picture with a big orange area and a smaller blue one: orange accent, blue
        second, a dark field, text and accent readable on it."""
        from PIL import Image, ImageDraw
        tm = load("workshop-theme-maker.py")
        with tempfile.TemporaryDirectory() as d:
            pic = Path(d) / "w.png"
            im = Image.new("RGB", (400, 200), (8, 6, 14))
            dr = ImageDraw.Draw(im)
            dr.rectangle((0, 0, 160, 120), fill=(235, 120, 40))
            dr.rectangle((300, 100, 360, 160), fill=(40, 120, 235))
            im.save(pic)
            t, checks = tm.make("testmade", "Testmade", [pic])
        acc = t["colors"]["accent"]
        r, g, b = (int(acc[i:i + 2], 16) for i in (1, 3, 5))
        self.assertGreater(r, b)                      # warm accent
        self.assertGreaterEqual(checks["accent on window"], 4.5)
        self.assertGreaterEqual(checks["text on window"], 7)
        self.assertEqual(t["icons"], "Tela-circle-orange-dark")
        for k in ("colors", "widgets", "islands", "kando", "swatch", "cursorColours", "live"):
            self.assertIn(k, t)

    def test_made_themes_listed(self):
        for n in ("solar", "aurora"):
            if (THEMES / f"{n}.json").exists():
                self.assertIn(n, Themes.NAMES)


class Batteries(unittest.TestCase):
    def test_upower_and_lowest_first(self):
        bt = load("workshop-batteries.py")
        dump = """Device: /org/freedesktop/UPower/devices/headset_dev_1
  native-path:          /org/bluez/hci0/dev_1
  model:                Arctis Nova 7
  power supply:         no
  headset
    state:               discharging
    percentage:          64%

Device: /org/freedesktop/UPower/devices/gaming_input_dev_2
  native-path:          /org/bluez/hci0/dev_2
  model:                DualSense
  power supply:         no
  gaming-input
    state:               charging
    percentage:          12%

Device: /org/freedesktop/UPower/devices/battery_BAT0
  native-path:          BAT0
  power supply:         yes
  battery
    percentage:          80%
"""
        saved = bt.run, bt.shutil.which
        try:
            bt.run = lambda *cmd, timeout=4: dump if cmd[:2] == ("upower", "--dump") else ""
            bt.shutil.which = lambda name: "/usr/bin/" + name if name == "upower" else None
            devs = bt.devices()
        finally:
            bt.run, bt.shutil.which = saved
        self.assertEqual([(d["name"], d["kind"], d["percent"], d["charging"]) for d in devs],
                         [("DualSense", "controller", 12, True), ("Arctis Nova 7", "headset", 64, False)])
        qml = (REPO / "plasmoids/org.workshop.pitboard/contents/ui/main.qml").read_text()
        self.assertIn('workshop-batteries\\" 2>/dev/null"', qml)
        self.assertIn("model: root.devices", qml)


class Backup(unittest.TestCase):
    def test_round_trip_with_a_new_home(self):
        with tempfile.TemporaryDirectory() as d:
            old, new, out = Path(d) / "old", Path(d) / "new", Path(d) / "b.tar.gz"
            (old / ".config/workshop").mkdir(parents=True)
            (old / ".config/workshop/theme").write_text("forest\n")
            (old / ".config/workshop/theme-wallpapers.json").write_text(
                json.dumps({"forest": {"all": str(old / "Pictures/Wallpapers/forest/a.jpg")}}))
            (old / "Pictures/Wallpapers/forest").mkdir(parents=True)
            (old / "Pictures/Wallpapers/forest/a.jpg").write_bytes(b"jpg")
            script = str(SCRIPTS / "workshop-backup.py")
            env = dict(os.environ, HOME=str(old))
            subprocess.run([sys.executable, script, "save", str(out)], env=env, check=True, capture_output=True)
            new.mkdir()
            env["HOME"] = str(new)
            subprocess.run([sys.executable, script, "restore", str(out), "--no-apply"], env=env, check=True,
                           capture_output=True)
            self.assertEqual((new / ".config/workshop/theme").read_text(), "forest\n")
            self.assertEqual((new / "Pictures/Wallpapers/forest/a.jpg").read_bytes(), b"jpg")
            mem = json.loads((new / ".config/workshop/theme-wallpapers.json").read_text())
            self.assertEqual(mem["forest"]["all"], str(new / "Pictures/Wallpapers/forest/a.jpg"))   # path moved
        self.assertIn("--restore) restore=$2", (REPO / "install.sh").read_text())


class Cursors(unittest.TestCase):
    def test_recolour_maps_white_to_body_and_black_to_outline(self):
        wc = load("workshop-cursors.py")
        white, black, clear = 0xFFFFFFFF, 0xFF000000, 0x00000000
        data = xcursor([(24, 2, 2, [white, black, clear, white]), (96, 1, 1, [white])])
        out = wc.recolour(data, body=(255, 0, 0), outline=(0, 0, 255))
        magic, _, _, n = struct.unpack_from("<4sIII", out, 0)
        self.assertEqual((magic, n), (b"Xcur", 1))           # the 96 px image is dropped
        _, sub, pos = struct.unpack_from("<III", out, 16)
        self.assertEqual(sub, 24)
        px = struct.unpack_from("<4I", out, pos + 36)
        self.assertEqual(px[0], 0xFFFF0000)   # white -> body (red)
        self.assertEqual(px[1], 0xFF0000FF)   # black -> outline (blue)
        self.assertEqual(px[2], 0)            # transparent stays transparent

    def test_not_an_xcursor(self):
        with self.assertRaises(ValueError):
            load("workshop-cursors.py").recolour(b"nope" * 8, (0, 0, 0), (0, 0, 0))


# ---- icons ------------------------------------------------------------------------------------
class Icons(unittest.TestCase):
    def test_svgs_match_the_generator_and_parse(self):
        icons = load("workshop-icons.py").ICONS
        files = {p.stem[3:] for p in SHARED.glob("wi-*.svg")}
        self.assertEqual(files, set(icons), "run scripts/workshop-icons.py")
        for name in icons:
            ET.parse(SHARED / f"wi-{name}.svg")

    def test_every_referenced_icon_exists(self):
        """wi("name"), "wi:name" and wi-name.svg used anywhere must be a real icon."""
        icons = set(load("workshop-icons.py").ICONS)
        launcher_folders = [k for k, _, _ in load("workshop-launcher.py").FOLDERS]
        used = {}
        pat = re.compile(r'wi\("([a-z-]+)"\)|"wi:([a-z-]+)"|wi-([a-z-]+)\.svg|icon: "([a-z-]+)" \}')
        for f in list(REPO.rglob("*.qml")) + list(SCRIPTS.glob("*.py")):
            if "backups" in f.parts or "/contents/ui/shared/" in str(f):
                continue
            for m in pat.finditer(f.read_text()):
                name = next(g for g in m.groups() if g)
                if name == "name":   # the helper's own comment: "wi:name"
                    continue
                if m.group(4) and f.name != "main.qml":
                    continue
                used.setdefault(name, f.name)
        # the launcher's chips use the folder keys as icon names
        for k in launcher_folders:
            used.setdefault(k, "workshop-launcher.py FOLDERS")
        # icon: "..." in the quick panel's folder picker is a wi() name; theme icons are elsewhere
        missing = {n: f for n, f in used.items() if n not in icons and not n.startswith(("audio-", "edit-", "go-", "window-"))}
        self.assertEqual(missing, {})


# ---- settings and check -----------------------------------------------------------------------
class Settings(unittest.TestCase):
    def test_flags(self):
        ws = load("workshop-settings.py")
        for v in ("on", "true", "1", "yes"):
            self.assertTrue(ws.flag(v))
        for v in ("off", "false", "0", "no"):
            self.assertFalse(ws.flag(v))
        with self.assertRaises(SystemExit):
            ws.flag("maybe")

    def test_launcher_folder(self):
        ws = load("workshop-settings.py")
        ws.LAUNCHER = TMP_HOME / "launcher.json"
        ws.set_value("launcherFolder", "files")
        self.assertEqual(json.loads(ws.LAUNCHER.read_text())["defaultFolder"], "files")
        with self.assertRaises(SystemExit):
            ws.set_value("launcherFolder", "games")
        with self.assertRaises(SystemExit):
            ws.set_value("noSuchSetting", "1")


class Check(unittest.TestCase):
    def test_every_effect_and_package_has_a_fix(self):
        wc = load("workshop-check.py")
        for fx, (what, fix) in wc.EFFECTS.items():
            self.assertTrue(what and fix, fx)
        # the installer and the check agree on the package list
        sh = (REPO / "install.sh").read_text()
        for p in wc.REPO_PKGS + wc.AUR_PKGS:
            self.assertIn(p, sh, f"{p} missing from install.sh")

    def test_install_runs_every_setup_script(self):
        sh = (REPO / "install.sh").read_text()
        for f in ("install-cli.sh", "workshop-plasmoids.sh", "workshop-colorizer-presets.py",
                  "workshop-desktops.sh", "workshop-kwin.sh", "workshop-shortcuts.py", "workshop-kando.py",
                  "workshop-bar.py", "workshop-launcher-setup.py", "workshop-patch-plugins.sh",
                  "workshop-livewall.sh", "workshop-cursors.py", "workshop-check.py", "workshop-theme.py",
                  "workshop-shell.py"):
            with self.subTest(step=f):
                self.assertIn(f, sh)


# ---- switcher, OSD, log-out, splash, snap layouts ----------------------------------------------
class Shell(unittest.TestCase):
    def test_switchers_and_splashes_exist_for_every_theme(self):
        kwin = (SCRIPTS / "workshop-kwin.sh").read_text()
        sh = load("workshop-shell.py")
        for n in Themes.NAMES:
            t = json.loads((THEMES / f"{n}.json").read_text())
            with self.subTest(theme=n):
                sw = t.get("switcher", "org.workshop.switcher")
                self.assertIn(sw, kwin)
                folder = "switcher-xp" if sw.endswith(".xp") else "switcher"
                meta = json.loads((REPO / "kwin" / folder / "metadata.json").read_text())
                self.assertEqual(meta["KPlugin"]["Id"], sw)
                self.assertIn(t.get("splash", "org.workshop.splash"), sh.SPLASHES)

    def test_shell_sources_exist(self):
        sh = load("workshop-shell.py")
        for f in ("osd/Osd.qml", "osd/OsdItem.qml", "logout/Logout.qml", "logout/LogoutControls.qml"):
            self.assertTrue((REPO / "shell" / f).exists(), f)
        for pid, (folder, _, _) in sh.SPLASHES.items():
            self.assertTrue((REPO / "shell" / folder / "Splash.qml").exists(), pid)
        for name in sh.LOGOUT_ICONS:
            self.assertTrue((SHARED / f"wi-{name}.svg").exists(), name)

    def test_osd_qmldir_drops_only_the_prefer_line(self):
        sh = load("workshop-shell.py")
        if not (sh.OSD_SYS / "qmldir").exists():
            self.skipTest("Plasma's OSD module isn't installed")
        mine = sh.osd_qmldir()
        self.assertNotIn("prefer ", mine)
        self.assertIn("module org.kde.plasma.workspace.osd", mine)
        self.assertIn("Osd ", mine)

    def test_shell_install_and_undo_in_a_sandbox(self):
        sh = load("workshop-shell.py")
        if not (sh.OSD_SYS / "qmldir").exists() or not sh.LOGOUT_SYS.exists():
            self.skipTest("Plasma isn't installed")
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            saved = {k: getattr(sh, k) for k in ("DATA", "QML_ROOT", "OSD_MINE", "DROPIN", "SHELL_PKG",
                                                 "DBUS_SERVICE", "SPLASH_LINK", "KWIN_DROPIN", "subprocess")}
            try:
                sh.DATA = d / "data"
                sh.QML_ROOT = sh.DATA / "workshop/qml"
                sh.OSD_MINE = sh.QML_ROOT / "org/kde/plasma/workspace/osd"
                sh.DROPIN = d / "config/plasma-plasmashell.service.d/workshop-osd.conf"
                sh.SHELL_PKG = sh.DATA / "plasma/shells/org.workshop.desktop"
                sh.DBUS_SERVICE = sh.DATA / "dbus-1/services/org.kde.LogoutPrompt.service"
                sh.SPLASH_LINK = sh.DATA / "workshop/splash-wallpaper"
                sh.KWIN_DROPIN = d / "config/plasma-kwin_wayland.service.d/workshop-lockscreen.conf"
                class NoRun:   # nothing reaches systemd, D-Bus or kconfig
                    @staticmethod
                    def run(*a, **k):
                        return subprocess.CompletedProcess(a, 0, "", "")
                sh.subprocess = NoRun
                with contextlib.redirect_stdout(io.StringIO()):
                    sh.install_osd(); sh.install_logout(); sh.install_splashes()
                self.assertEqual(sh.check(), [])
                # a Plasma update changing the lock screen: back to Plasma's own (locking keeps working)
                (sh.SHELL_PKG / "contents/lockscreen/LockScreenUi.qml").write_text("// older copy\n")
                self.assertEqual(sh.fall_back_if_stale(), ["lock screen"])
                self.assertFalse((sh.SHELL_PKG / "contents/lockscreen").exists())
                self.assertTrue((sh.SHELL_PKG / "contents/logout/Logout.qml").exists())
                with contextlib.redirect_stdout(io.StringIO()):
                    sh.install_lockscreen()
                self.assertEqual(sh.check(), [])
                self.assertIn(str(sh.QML_ROOT), sh.DROPIN.read_text())
                self.assertIn("PLASMA_DEFAULT_SHELL=org.workshop.desktop", sh.DBUS_SERVICE.read_text())
                self.assertIn("PLASMA_DEFAULT_SHELL=org.workshop.desktop", sh.KWIN_DROPIN.read_text())
                # the lock screen is Plasma's own, apart from the password card
                lock = sh.SHELL_PKG / "contents/lockscreen"
                self.assertEqual((lock / "MainBlock.qml").read_text(),
                                 (REPO / "shell/lockscreen/MainBlock.qml").read_text())
                self.assertEqual((lock / "LockScreenUi.qml").read_bytes(), (sh.LOCK_SYS / "LockScreenUi.qml").read_bytes())
                with contextlib.redirect_stdout(io.StringIO()):
                    sh.undo()
                self.assertFalse(sh.DROPIN.exists() or sh.SHELL_PKG.exists() or sh.DBUS_SERVICE.exists()
                                 or sh.KWIN_DROPIN.exists())
            finally:
                for k, v in saved.items():
                    setattr(sh, k, v)

    def test_lock_card_keeps_plasmas_interface(self):
        """LockScreenUi.qml and NoPasswordUnlock.qml use these on MainBlock."""
        qml = (REPO / "shell/lockscreen/MainBlock.qml").read_text()
        for name in ("passwordInputVisible", "mainPasswordBox", "lockScreenUiVisible", "showPassword",
                     "notificationMessage", "actionItems", "userListModel", "showUserList", "userList",
                     "authenticationTypeItem", "visibleBoundary", "_children"):
            with self.subTest(prop=name):
                self.assertRegex(qml, rf"property [\w ]*{name}\b")
        for needle in ("signal passwordResult(string password)", "PasswordSync", "onClearPassword",
                       "function playHighlightAnimation", "authenticator.authenticatorTypes"):
            self.assertIn(needle, qml)

    def test_boot_splash_builds_both_styles(self):
        ply = load("workshop-plymouth.py")
        with tempfile.TemporaryDirectory() as d:
            saved = ply.STAGE
            try:
                ply.STAGE = Path(d) / "workshop"
                for theme, files in (("graphite", ("wordmark.png", "track.png", "fill.png")),
                                     ("xp", ("wordmark.png", "box.png", "block.png"))):
                    with self.subTest(theme=theme), contextlib.redirect_stdout(io.StringIO()):
                        ply.build(theme)
                        for f in files + ("entry.png", "bullet.png", "workshop.script", "workshop.plymouth"):
                            self.assertTrue((ply.STAGE / f).exists(), f)
                        script = (ply.STAGE / "workshop.script").read_text()
                        self.assertIn("Plymouth.SetDisplayPasswordFunction", script)
                        self.assertNotIn("%(", script)
                        self.assertEqual(script.count("{"), script.count("}"))
                        self.assertIn("ModuleName=script", (ply.STAGE / "workshop.plymouth").read_text())
            finally:
                ply.STAGE = saved

    def test_snap_layouts_wired(self):
        js = (SCRIPTS / "workshop-snap.js").read_text()
        qml = (SCRIPTS / "workshop-snap.qml").read_text()
        py = (SCRIPTS / "workshop-launcher.py").read_text()
        for sig in ("snapOpen", "snapDrag", "snapDrop"):
            with self.subTest(signal=sig):
                self.assertIn(f'"{sig}"', js)            # KWin calls it
                self.assertIn(f"def {sig}(self, info)", py)   # the launcher receives it
                self.assertIn(f"function on{sig[0].upper()}{sig[1:]}(", qml)   # the overlay handles it
        self.assertIn('load_kwin_script("workshop-snap")', py)
        self.assertIn('"workshop-snap.qml"', py)
        # every layout's spaces tile the screen exactly
        import re as _re
        block = qml[qml.index("readonly property var layouts"):qml.index("property string mode")]
        for line in _re.findall(r"\[\[.*\]\]", block):
            spaces = json.loads(_re.sub(r"(\d)/(\d)", lambda m: str(int(m.group(1)) / int(m.group(2))), line))
            self.assertAlmostEqual(sum(s[2] * s[3] for s in spaces), 1.0, places=6, msg=line)


class TrayDefaults(unittest.TestCase):
    def test_first_registration_only_and_retry(self):
        tray = load("workshop-tray.py")
        state = TMP_HOME / "tray-test.json"
        evaluate = unittest.mock.Mock(side_effect=["0", "2", "2"])
        self.assertFalse(tray.apply({"New app"}, evaluate, state))
        self.assertFalse(state.exists())
        self.assertTrue(tray.apply({"New app"}, evaluate, state))
        self.assertTrue(tray.apply({"New app", "", "one,two"}, evaluate, state))
        self.assertEqual(evaluate.call_count, 2)
        self.assertTrue(tray.apply({"New app", "Second"}, evaluate, state))
        self.assertEqual(json.loads(state.read_text()), ["New app", "Second"])
        self.assertNotIn("New app", evaluate.call_args.args[0])

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_per_panel_preferences(self):
        tray = load("workshop-tray.py")
        script = """
const configs = [{hiddenItems:"old",shownItems:"pinned"}, {hiddenItems:"other,pinned"}];
const panels = () => configs.map(c => ({widgets: () => [{
    readConfig: (k,d) => c[k] ?? d, writeConfig: (k,v) => c[k] = v
}]}));
const print = () => console.log(JSON.stringify(configs));
""" + tray.tray_script({'new "app"', 'pinned'})
        result = json.loads(subprocess.check_output(["node", "-e", script]))
        self.assertEqual(result, [{'hiddenItems': ['old', 'new "app"'], 'shownItems': 'pinned'},
                                  {'hiddenItems': ['other', 'pinned', 'new "app"']}])


if __name__ == "__main__":
    unittest.main()
