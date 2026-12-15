#!/usr/bin/env python3
"""The hourly record of memory, swap and cores, and the report status shows.

  record.py record          add a reading of every slice to the record
  record.py report DAYS     show the last DAYS days, the record and the
                            kernel's figures now together

The kernel keeps a person's figures only while their slice exists, and a
reboot clears everyone's. Each reading keeps them: the peaks the kernel holds
(memory.peak and memory.swap.peak, so a burst between two readings is not
lost), and the counts of programs ended and time held back at the core
maximum. What happened between the last reading and a reboot is lost.

The record is /var/lib/team-box/record/readings, one line a slice a reading.
Readings older than 30 days are dropped. It is not backed up.
"""

import os
import pwd
import re
import subprocess
import sys
import time

CGROUP = "/sys/fs/cgroup"
RECORD = "/var/lib/team-box/record/readings"
KEEP_DAYS = 30
FIELDS = ["time", "life", "slice", "mem", "mem_peak", "swap", "swap_peak",
          "oom", "oom_kill", "throttled", "stall_some", "stall_full"]
COUNTERS = ["oom", "oom_kill", "throttled", "stall_some", "stall_full"]


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return default


def number(path):
    text = read(path).strip()
    return int(text) if text.isdigit() else 0


def keyed(path, key):
    for line in read(path).splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[0] == key:
            return int(parts[1])
    return 0


def stall(path, kind):
    for line in read(path).splitlines():
        if line.startswith(kind + " "):
            return int(line.rsplit("total=", 1)[1])
    return 0


def boot_id():
    return read("/proc/sys/kernel/random/boot_id").strip()


def slices():
    """Every slice to read: each person's, the pool and the system."""
    found = {"pool": "user.slice", "system": "system.slice"}
    for name in sorted(os.listdir(os.path.join(CGROUP, "user.slice"))):
        m = re.fullmatch(r"user-(\d+)\.slice", name)
        if m:
            found["uid:" + m.group(1)] = "user.slice/" + name
    return found


def reading(now, boot, key, path):
    d = os.path.join(CGROUP, path)
    try:
        inode = os.stat(d).st_ino
    except OSError:
        return None
    return {
        "time": now,
        # A slice made again, after a reboot or a person's last sign-out
        # without lingering, starts its counts and peaks from nothing.
        "life": "%s/%d" % (boot, inode),
        "slice": key,
        "mem": number(d + "/memory.current"),
        "mem_peak": number(d + "/memory.peak"),
        "swap": number(d + "/memory.swap.current"),
        "swap_peak": number(d + "/memory.swap.peak"),
        # Times this slice's own limit was reached, and its programs ended.
        "oom": keyed(d + "/memory.events.local", "oom"),
        "oom_kill": keyed(d + "/memory.events", "oom_kill"),
        "throttled": keyed(d + "/cpu.stat", "throttled_usec"),
        "stall_some": stall(d + "/memory.pressure", "some"),
        "stall_full": stall(d + "/memory.pressure", "full"),
    }


def now_readings():
    now, boot = int(time.time()), boot_id()
    out = []
    for key, path in slices().items():
        r = reading(now, boot, key, path)
        if r:
            out.append(r)
    return out


def load():
    rows = []
    for line in read(RECORD).splitlines():
        parts = line.split("\t")
        if len(parts) != len(FIELDS):
            continue
        row = dict(zip(FIELDS, parts))
        for f in FIELDS:
            if f not in ("life", "slice"):
                row[f] = int(row[f])
        rows.append(row)
    return rows


def record():
    now = int(time.time())
    rows = [r for r in load() if r["time"] >= now - KEEP_DAYS * 86400]
    rows += now_readings()
    os.makedirs(os.path.dirname(RECORD), mode=0o700, exist_ok=True)
    with open(RECORD + ".new", "w") as f:
        for r in rows:
            f.write("\t".join(str(r[k]) for k in FIELDS) + "\n")
    os.chmod(RECORD + ".new", 0o600)
    os.replace(RECORD + ".new", RECORD)


def summarise(rows, since):
    """Per slice, over the readings from `since` on: the highest peaks, and
    how much each count grew."""
    out = {}
    last = {}
    for r in sorted(rows, key=lambda r: r["time"]):
        key = r["slice"]
        prev = last.get(key)
        last[key] = r
        same = prev is not None and prev["life"] == r["life"]
        if r["time"] < since:
            continue
        s = out.setdefault(key, {"mem_peak": 0, "swap_peak": 0, **{c: 0 for c in COUNTERS}})
        for c in COUNTERS:
            s[c] += r[c] - prev[c] if same else r[c]
        for p, cur in (("mem_peak", "mem"), ("swap_peak", "swap")):
            # A peak that rose since the last reading happened in between;
            # one that did not may be older than the period, so only the use
            # at the reading counts then.
            if not same or r[p] > prev[p]:
                v = r[p]
            else:
                v = r[cur]
            s[p] = max(s[p], v)
        s["now"] = r
    return out


def gb(n):
    return "%.1f" % (n / 1073741824)


def figure(path):
    text = read(path).strip()
    return gb(int(text)) if text.isdigit() else "-"


def name_of(uid):
    try:
        return pwd.getpwuid(int(uid)).pw_name
    except (KeyError, ValueError):
        return "uid " + uid


def meminfo():
    info = {}
    for line in read("/proc/meminfo").splitlines():
        k, v = line.split(":", 1)
        info[k] = int(v.split()[0]) * 1024
    return info


def kills(days):
    """Programs ended for memory, from the kernel's own lines in the journal."""
    try:
        text = subprocess.run(
            ["journalctl", "-k", "-q", "-o", "short-iso", "--since", "-%dd" % days, "--no-pager"],
            capture_output=True, text=True, timeout=60).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    out = []
    for line in text.splitlines():
        if "oom-kill:" not in line:
            continue
        stamp = line.split()[0]
        fields = dict(p.split("=", 1) for p in line.split("oom-kill:", 1)[1].split(",") if "=" in p)
        memcg = fields.get("oom_memcg", "")
        if fields.get("constraint") != "CONSTRAINT_MEMCG":
            why = "the whole machine ran out"
        elif re.fullmatch(r"/user\.slice/user-\d+\.slice", memcg):
            why = "at their own memory maximum"
        elif memcg == "/user.slice":
            why = "the pool ran out"
        else:
            why = "a limit on " + memcg
        out.append((stamp[:16].replace("T", " "), name_of(fields.get("uid", "?")), fields.get("task", "?"), why))
    return out


def report(days):
    now = int(time.time())
    live = {r["slice"]: r for r in now_readings()}
    s = summarise(load() + list(live.values()), now - days * 86400)
    limits = dict(line.split("=", 1) for line in subprocess.run(
        ["team-box-limits", "values"], capture_output=True, text=True).stdout.splitlines() if "=" in line)
    mib = 1048576

    print("MEMORY AND CORES, the last %d days" % days)
    info = meminfo()
    pool = s.get("pool", {})
    system = s.get("system", {})
    pool_now = live.get("pool")
    in_use = info["MemTotal"] - info["MemAvailable"]
    pool_held = (pool_now["mem"] - keyed(CGROUP + "/user.slice/memory.stat", "file")) if pool_now else 0
    print("  Reserved for the system  %s GB; the system uses %s GB now, outside the page cache"
          % (gb(int(limits.get("system_mib", 0)) * mib), gb(max(0, in_use - pool_held))))
    print("  Shared by people          %s GB; in use %s GB now, %s GB at the peak; it ran out %d time(s)"
          % (gb(int(limits.get("pool_mib", 0)) * mib), gb(pool_now["mem"]) if pool_now else "-",
             gb(pool.get("mem_peak", 0)), pool.get("oom", 0)))
    print("  Swap                      %s GB; in use %s GB now, %s GB at the peak, of which people %s GB now"
          % (gb(info["SwapTotal"]), gb(info["SwapTotal"] - info["SwapFree"]), gb(pool.get("swap_peak", 0)),
             gb(pool_now["swap"]) if pool_now else "-"))
    pressure = read(CGROUP + "/user.slice/memory.pressure").splitlines()
    some = dict(p.split("=") for p in pressure[0].split()[1:]) if pressure else {}
    print("  Memory pressure           people waited on memory %s%% of the last minute, %s%% of the last 5;"
          " %d s in all in the period" % (some.get("avg60", "-"), some.get("avg300", "-"), pool.get("stall_some", 0) // 1000000))
    if system:
        print("  System services           %s GB at the peak, page cache included" % gb(system.get("mem_peak", 0)))
    print("")

    people = sorted((k for k in s if k.startswith("uid:")), key=lambda k: name_of(k[4:]))
    print("%-16s %-24s %-24s %-7s %s" % ("PERSON", "MEMORY GB now/peak/most", "SWAP GB now/peak/most", "ENDED", "HELD BACK"))
    for key in people:
        p = s[key]
        r = live.get(key)
        d = os.path.join(CGROUP, "user.slice", "user-%s.slice" % key[4:])
        mem = "%s/%s/%s" % (gb(r["mem"]) if r else "-", gb(p["mem_peak"]), figure(d + "/memory.max") if r else "-")
        swap = "%s/%s/%s" % (gb(r["swap"]) if r else "-", gb(p["swap_peak"]), figure(d + "/memory.swap.max") if r else "-")
        print("%-16s %-24s %-24s %-7d %d s" % (name_of(key[4:]), mem, swap, p["oom_kill"], p["throttled"] // 1000000))
    if not people:
        print("(nobody has a reading yet)")

    ended = kills(days)
    if ended:
        print("")
        print("PROGRAMS ENDED FOR MEMORY (UTC)")
        for stamp, who, task, why in ended[-20:]:
            print("  %s  %-16s %-16s %s" % (stamp, who, task, why))


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "record":
        record()
    elif len(sys.argv) == 3 and sys.argv[1] == "report" and sys.argv[2].isdigit():
        report(int(sys.argv[2]))
    else:
        sys.exit(__doc__)


main()
