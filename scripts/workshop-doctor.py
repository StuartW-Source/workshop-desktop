#!/usr/bin/env python3
"""Gather what's needed for a bug report, with your name, machine name and paths blanked.

    workshop-doctor              write the report to Documents/workshop-doctor.txt
    workshop-doctor --print      print it instead
    workshop-doctor --out FILE   write it there

It collects versions (Plasma, KWin, Qt, kernel, the Workshop commit), the Workshop health
check, failed services and recent Plasma and KWin errors. Your user name, host name, home
folder, e-mail addresses, IP and MAC addresses are replaced. Read it before you share it:
the blanking is thorough but automatic, and it can't know what else you consider private.
"""
import getpass
import os
import re
import socket
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent


def run(*cmd, timeout=60):
    try:
        r = subprocess.run(list(cmd), capture_output=True, text=True, timeout=timeout)
        return (r.stdout + (("\n" + r.stderr) if r.returncode and r.stderr else "")).strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"(couldn't run {cmd[0]}: {e.__class__.__name__})"


def scrub(text):
    """Blank what identifies the person or machine."""
    user, host = getpass.getuser(), socket.gethostname()
    text = text.replace(str(HOME), "~")
    for word, repl in ((user, "<user>"), (host, "<host>")):
        if word and len(word) > 2:
            text = re.sub(rf"(?<![A-Za-z0-9]){re.escape(word)}(?![A-Za-z0-9])", repl, text)
            text = text.replace(word, repl)   # inside paths and unit names too
    text = re.sub(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+", "<email>", text)
    text = re.sub(r"\b(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b", "<mac>", text)
    text = re.sub(r"\b\d{1,3}(?:\.\d{1,3}){3}\b", "<ip>", text)
    text = re.sub(r"\b(?:[0-9a-fA-F]{1,4}:){4,7}[0-9a-fA-F]{1,4}\b", "<ip6>", text)
    return text


def section(title, body):
    return f"## {title}\n{body.strip() or '(nothing)'}\n"


def tail(text, n):
    """The last n distinct lines, each with how often it repeated."""
    counts = {}
    for line in text.splitlines():
        counts[line] = counts.get(line, 0) + 1
    lines = [f"{line}  (x{c})" if c > 1 else line for line, c in counts.items()]
    return "\n".join(lines[-n:])


def report():
    commit = run("git", "-C", str(REPO), "log", "-1", "--format=%h %s (%cs)")
    dirty = run("git", "-C", str(REPO), "status", "--short").count("\n") + 1 if run("git", "-C", str(REPO), "status", "--short") else 0
    os_rel = {}
    try:
        for line in Path("/etc/os-release").read_text().splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                os_rel[k] = v.strip('"')
    except OSError:
        pass
    versions = "\n".join([
        f"Workshop: {commit}" + (f" (+{dirty} changed files)" if dirty else ""),
        f"OS: {os_rel.get('PRETTY_NAME', '?')}",
        f"Kernel: {run('uname', '-r')}",
        f"Plasma: {run('plasmashell', '--version')}",
        f"KWin: {run('kwin_wayland', '--version')}",
        f"Qt: {run('qmake6', '-query', 'QT_VERSION')}",
        f"Session: {os.environ.get('XDG_SESSION_TYPE', '?')} / {os.environ.get('XDG_CURRENT_DESKTOP', '?')}",
        f"Python: {sys.version.split()[0]}",
    ])
    parts = [
        "# Workshop doctor\nNames, paths and addresses are blanked automatically; read it before sharing.\n",
        section("Versions", versions),
        section("Health check", run(sys.executable, str(REPO / "scripts" / "workshop-check.py"))),
        section("KWin effects", run(sys.executable, str(REPO / "scripts" / "workshop-storage.py"), "effects")),
        section("Failed services", run("systemctl", "--user", "--failed", "--no-legend", "--plain")
                + "\n" + run("systemctl", "--failed", "--no-legend", "--plain")),
        section("Plasma errors (this boot, last 40)", tail(run(
            "journalctl", "--user", "-b", "-u", "plasma-plasmashell", "-p", "err", "--no-pager", "-o", "cat"), 40)),
        section("KWin errors (this boot, last 25)", tail(run(
            "journalctl", "--user", "-b", "-t", "kwin_wayland", "-p", "warning", "--no-pager", "-o", "cat"), 25)),
        section("Workshop settings", run(sys.executable, str(REPO / "scripts" / "workshop-settings.py"))),
    ]
    return scrub("\n".join(parts))


def main():
    a = sys.argv[1:]
    if "-h" in a or "--help" in a:
        sys.exit(__doc__)
    text = report()
    if "--print" in a:
        print(text)
        return
    out = Path(a[a.index("--out") + 1]).expanduser() if "--out" in a and a.index("--out") + 1 < len(a) \
        else HOME / "Documents" / "workshop-doctor.txt"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text + "\n")
    print(f"Wrote {str(out).replace(str(HOME), '~')} ({len(text.splitlines())} lines). Read it, then attach it to your bug report.")


if __name__ == "__main__":
    main()
