#!/usr/bin/env python3
"""Btrfs snapshots (snapper), for the lamps card.

    workshop-snapshots list [N]        JSON: {"snapshots": [{number, type, date, description}], "error": ""}
    workshop-snapshots create [TEXT]   take a snapshot now (a description is optional)

Reading snapshots needs snapper to let you in. If it doesn't, "error" is "permission" and "fix" is
the one command that allows it (it asks for your password; run it yourself).
CachyOS's snap-pac already takes a snapshot before and after every pacman update.
"""
import getpass
import json
import subprocess
import sys

CONFIG = "root"


def snapper(*args):
    return subprocess.run(["snapper", "-c", CONFIG, "--jsonout", *args], capture_output=True, text=True, timeout=30)


def listing(n=5):
    if subprocess.run(["which", "snapper"], capture_output=True).returncode:
        return {"snapshots": [], "error": "missing"}
    r = snapper("list", "--disable-used-space")
    if r.returncode:
        low = (r.stderr + r.stdout).lower()
        if "permission" in low:
            return {"snapshots": [], "error": "permission",
                    "fix": f"sudo snapper -c {CONFIG} set-config ALLOW_USERS={getpass.getuser()} SYNC_ACL=yes"}
        return {"snapshots": [], "error": "failed"}
    try:
        rows = json.loads(r.stdout).get(CONFIG, [])
    except ValueError:
        return {"snapshots": [], "error": "failed"}
    snaps = [{"number": x["number"], "type": x["type"], "date": x.get("date", ""),
              "description": x.get("description", "")} for x in rows if x.get("number")]
    snaps.sort(key=lambda x: -x["number"])
    return {"snapshots": snaps[:n], "error": ""}


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "list":
        try:
            n = max(1, min(50, int(a[1]))) if len(a) > 1 else 5
        except ValueError:
            sys.exit("N: a whole number")
        print(json.dumps(listing(n)))
    elif a[0] == "create":
        r = snapper("create", "-d", " ".join(a[1:]) or "Workshop")
        if r.returncode:
            sys.exit("couldn't take a snapshot (snapper needs your permission: run workshop-snapshots list)")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
