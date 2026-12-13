#!/usr/bin/env python3
"""Pick backups out of `restic snapshots --json`, read from standard input.

  snapshots.py latest TAG        the newest backup with the tag
  snapshots.py pick TAG TIME     the newest backup with the tag at or before TIME (UTC)
  snapshots.py list TAG          every backup with the tag, oldest first
  snapshots.py newest            the newest backup of every tag

Lines printed are: id, time in UTC, seconds since 1970, tag.
Exits 1 when nothing matches.
"""

import json
import re
import sys
from datetime import datetime, timezone


def when(text):
    # restic writes nanoseconds; Python reads at most microseconds.
    text = re.sub(r"\.(\d{1,6})\d*", r".\1", text).replace("Z", "+00:00")
    return datetime.fromisoformat(text).astimezone(timezone.utc)


def asked(text):
    for form in ("%Y-%m-%dT%H:%M:%S", "%Y-%m-%dT%H:%M", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            return datetime.strptime(text, form).replace(tzinfo=timezone.utc)
        except ValueError:
            pass
    sys.exit("team-box: write the time in UTC as 2026-01-31T14:30")


def show(snap, tag):
    time = when(snap["time"])
    print(snap["short_id"], time.strftime("%Y-%m-%dT%H:%M:%SZ"), int(time.timestamp()), tag)


def main():
    mode = sys.argv[1]
    snaps = sorted(json.load(sys.stdin) or [], key=lambda s: when(s["time"]))
    if mode == "newest":
        newest = {}
        for snap in snaps:
            for tag in snap.get("tags") or []:
                newest[tag] = snap
        for tag in sorted(newest):
            show(newest[tag], tag)
        return
    tag = sys.argv[2]
    snaps = [s for s in snaps if tag in (s.get("tags") or [])]
    if mode == "pick":
        limit = asked(sys.argv[3])
        snaps = [s for s in snaps if when(s["time"]) <= limit]
    if not snaps:
        sys.exit(1)
    if mode == "list":
        for snap in snaps:
            show(snap, tag)
    else:
        show(snaps[-1], tag)


main()
