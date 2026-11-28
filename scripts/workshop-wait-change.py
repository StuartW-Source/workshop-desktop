#!/usr/bin/python3 -IS
"""Block until one of the given files is written (or replaced), print its name, exit.

    workshop-wait-change.py ~/.config/workshop/palette.json ~/.config/workshop/theme

For widgets inside the system tray: Plasma's scripting can't reach them to bump their refresh
stamp after a theme switch, so they run this through the executable engine and reload when it
returns. It uses Linux inotify (no polling): it sleeps in the kernel until a write happens.
"""
import ctypes
import os
import struct
import sys

IN_CLOSE_WRITE, IN_MOVED_TO, IN_CREATE = 0x8, 0x80, 0x100


def main():
    files = [os.path.abspath(os.path.expanduser(f)) for f in sys.argv[1:]]
    if not files:
        sys.exit(__doc__)
    libc = ctypes.CDLL(None, use_errno=True)
    fd = libc.inotify_init()
    if fd < 0:
        sys.exit("inotify unavailable")
    names = {}
    for d in {os.path.dirname(f) for f in files}:
        wd = libc.inotify_add_watch(fd, d.encode(), IN_CLOSE_WRITE | IN_MOVED_TO | IN_CREATE)
        names[wd] = d
    wanted = set(files)
    while True:
        buf = os.read(fd, 4096)
        i = 0
        while i < len(buf):
            wd, mask, cookie, length = struct.unpack_from("iIII", buf, i)
            name = buf[i + 16:i + 16 + length].rstrip(b"\0").decode(errors="replace")
            i += 16 + length
            path = os.path.join(names.get(wd, ""), name)
            if path in wanted:
                print(path)
                return


if __name__ == "__main__":
    main()
