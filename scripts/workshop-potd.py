#!/usr/bin/env python3
"""Wallpaper of the day: Wikimedia Commons' picture of the day, with a theme made from it.

    workshop-potd              fetch today's picture, build the "potd" theme from it and apply it
    workshop-potd fetch        the same, without applying (the theme "potd" appears in the switcher)
    workshop-potd on [HH:MM]   do it every day at that time (default 08:00), and at login if missed
    workshop-potd off          stop doing it
    workshop-potd status       JSON: on, time, title of the last picture

The picture is freely licensed (see its Commons page, whose address is saved with it). Only
Commons is contacted, once a day, with a plain "workshop-desktop" client name. The picture goes in
~/Pictures/Wallpapers/potd (today's only; the last week is kept in potd-archive).
"""
import json
import re
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

HOME = Path.home()
HERE = Path(__file__).resolve().parent
WALLS = HOME / "Pictures" / "Wallpapers"
FOLDER = WALLS / "potd"
ARCHIVE = WALLS / "potd-archive"
STATE = HOME / ".config" / "workshop" / "potd.json"
UNITS = HOME / ".config" / "systemd" / "user"
UNIT = "workshop-potd"
UA = "workshop-desktop/1.0 (wallpaper of the day)"
MAX_BYTES = 30 * 1024 * 1024
THUMB_WIDTH = 3840


def get(url, limit=MAX_BYTES):
    if not re.match(r"^https://(?:api|upload|thumb)\.wikimedia\.org/", url):
        raise ValueError(f"not a Wikimedia address: {url}")
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=40) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise ValueError("picture too large")
    return data


def todays_picture(day=None):
    """(image url, title, page url) from Commons' picture of the day, via the Wikipedia feed."""
    day = day or time.strftime("%Y/%m/%d", time.gmtime())
    feed = json.loads(get(f"https://api.wikimedia.org/feed/v1/wikipedia/en/featured/{day}", 2_000_000))
    img = feed.get("image") or {}
    thumb = (img.get("thumbnail") or {}).get("source") or ""
    full = (img.get("image") or {}).get("source") or ""
    url = re.sub(r"/\d+px-", f"/{THUMB_WIDTH}px-", thumb.split("?")[0]) if "/thumb/" in thumb else (full or thumb)
    title = re.sub(r"\s+", " ", ((img.get("description") or {}).get("text") or img.get("title") or "Picture of the day"))[:80]
    page = (img.get("file_page") or "")
    if not url:
        raise ValueError("no picture in today's feed")
    return url, title, page


def fetch():
    url, title, page = todays_picture()
    data = get(url)
    ext = ".png" if data[:4] == b"\x89PNG" else ".jpg"
    FOLDER.mkdir(parents=True, exist_ok=True)
    ARCHIVE.mkdir(parents=True, exist_ok=True)
    for old in FOLDER.iterdir():
        if old.is_file():
            shutil.move(str(old), str(ARCHIVE / old.name))
    for old in sorted(ARCHIVE.iterdir(), key=lambda p: p.stat().st_mtime)[:-7]:
        old.unlink(missing_ok=True)
    pic = FOLDER / f"{time.strftime('%Y-%m-%d')}{ext}"
    pic.write_bytes(data)
    r = subprocess.run([sys.executable, str(HERE / "workshop-theme-maker.py"), "potd", "--from", str(pic),
                        "--title", "Picture of the day", "--force"], capture_output=True, text=True)
    if r.returncode:
        sys.exit("couldn't make the theme: " + (r.stderr.strip() or r.stdout.strip())[-300:])
    STATE.parent.mkdir(parents=True, exist_ok=True)
    cfg = load()
    cfg.update(title=title, page=page, date=time.strftime("%Y-%m-%d"))
    STATE.write_text(json.dumps(cfg, indent=1) + "\n")
    print(f"today: {title}")


def load():
    try:
        return json.loads(STATE.read_text())
    except (OSError, ValueError):
        return {}


def valid_time(t):
    m = re.fullmatch(r"(\d{1,2}):(\d{2})", t)
    if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
        sys.exit("time: HH:MM, e.g. 08:00")
    return f"{int(m.group(1)):02d}:{m.group(2)}"


def sh(*cmd):
    return subprocess.run(list(cmd), capture_output=True, text=True)


def turn_on(at):
    cfg = load()
    cfg.update(on=True, at=at)
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(cfg, indent=1) + "\n")
    UNITS.mkdir(parents=True, exist_ok=True)
    (UNITS / f"{UNIT}.service").write_text(
        "[Unit]\nDescription=Workshop wallpaper of the day\nAfter=network-online.target plasma-plasmashell.service\n\n"
        f"[Service]\nType=oneshot\nExecStart={sys.executable} {HERE / 'workshop-potd.py'}\n")
    (UNITS / f"{UNIT}.timer").write_text(
        f"[Unit]\nDescription=Workshop wallpaper of the day\n\n[Timer]\nOnCalendar=*-*-* {at}:00\nPersistent=true\n"
        "RandomizedDelaySec=120\n\n[Install]\nWantedBy=timers.target\n")
    sh("systemctl", "--user", "daemon-reload")
    sh("systemctl", "--user", "enable", "--now", f"{UNIT}.timer")
    print(f"wallpaper of the day: every day at {at}")


def main():
    a = sys.argv[1:]
    if a and a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if not a or a[0] == "fetch":
        try:
            fetch()
        except (OSError, ValueError) as e:
            sys.exit(f"couldn't get today's picture: {e}")
        if not a:
            sh(str(HOME / ".local/bin/workshop-theme"), "potd")
    elif a[0] == "on":
        turn_on(valid_time(a[1]) if len(a) > 1 else "08:00")
    elif a[0] == "off":
        cfg = load()
        cfg["on"] = False
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps(cfg, indent=1) + "\n")
        sh("systemctl", "--user", "disable", "--now", f"{UNIT}.timer")
        print("wallpaper of the day: off")
    elif a[0] == "status":
        cfg = load()
        print(json.dumps({"on": bool(cfg.get("on")), "at": cfg.get("at", "08:00"), "title": cfg.get("title", "")}))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
