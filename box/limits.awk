# How a machine is divided between the system and the people on it, and the
# figures setup recommends. One program for both sides: scripts/setup runs it
# on the admin's computer before anything is built, and the box runs it at
# every boot. Plain awk, so macOS's awk and Debian's mawk both run it.
#
# Input, with -v:
#   memory   the machine's memory in MiB
#   kind     "nominal" when memory is the instance type's size (setup), or
#            "kernel" when it is what the running kernel reports (the box)
#   cores    the machine's cores
#   swap user_swap user_memory user_cores
#            each a number, or "recommended" (or empty) to follow the machine
#   swap_disk  the swap disk's size in GiB, when known; the swap area never
#            passes it
#   type     the instance type, for the plan, when known
#   out      "values" (default) for key=value lines, or "plan" for the plan
#            as the admin reads it
#
# Every amount out is in MiB, except cores. A figure outside its range gives
# bad_<figure>=<the range>, and its value is held at the nearest end.

# The instance type's size, from what the kernel reports: the smallest of
# the sizes machines come in (2^n and 3 * 2^n GiB) that holds it. The kernel
# reports a few percent less than the type's size, never more.
function nominal_gib(mib,   s) {
  for (s = 0.5; ; s *= 2) {
    if (s * 1024 >= mib) return s
    if (s * 1.5 * 1024 >= mib) return s * 1.5
  }
}

# Reserved for the system: 2 GiB, and 1 GiB more at 32, 64, 128 and 256 GiB.
function system_gib(gib,   n) {
  n = 2
  if (gib >= 32) n++
  if (gib >= 64) n++
  if (gib >= 128) n++
  if (gib >= 256) n++
  return n
}

# The most memory one person can have: a list, not a rule. A machine between
# two listed sizes takes the smaller one's figure. Under 8 GiB it is the
# most the pool allows one person.
function rec_memory_gib(gib, pool_gib) {
  if (gib >= 256) return 32
  if (gib >= 128) return 24
  if (gib >= 64) return 18
  if (gib >= 32) return 12
  if (gib >= 16) return 6
  if (gib >= 8) return 3
  return pool_gib
}

# The most cores one person can have: 1, 2 and 3 at 2, 4 and 8 cores, then
# 6, and 6 more each time the cores double.
function rec_cores(c,   r, s) {
  if (c >= 16) {
    r = 6
    for (s = 32; s <= c; s *= 2) r += 6
    return r
  }
  if (c >= 8) return 3
  if (c >= 4) return 2
  if (c >= 2) return 1
  return c / 2
}

# A number as people read it: at most two decimals, no trailing zeros.
function num(x,   s) {
  s = sprintf("%.2f", x)
  sub(/0+$/, "", s)
  sub(/\.$/, "", s)
  return s
}

function gb(mib) { return num(int(mib / 1024 * 10 + 0.5) / 10) " GB" }

function given(v) { return v != "" && v != "recommended" }

function is_number(v) { return v ~ /^[0-9]+(\.[0-9][0-9]?)?$/ }

# Decide one figure: the recommendation, or the admin's, held within range.
# Sets V[name], REC[name], LO[name], HI[name], and BAD[name] when it was out.
function figure(name, v, rec, lo, hi, unit) {
  REC[name] = rec
  LO[name] = lo
  HI[name] = hi
  SET[name] = given(v) ? "set" : "recommended"
  if (!given(v)) { V[name] = rec; return }
  if (!is_number(v)) {
    BAD[name] = "a number, from " num(lo) " to " num(hi) unit
    V[name] = rec
    return
  }
  v += 0
  if (name == "swap" && v != int(v)) BAD[name] = "a whole number, from " num(lo) " to " num(hi) unit
  if (v < lo || v > hi) BAD[name] = "from " num(lo) " to " num(hi) unit
  if (name == "swap") v = int(v)
  V[name] = v < lo ? lo : (v > hi ? hi : v)
}

BEGIN {
  memory += 0
  cores += 0
  if (kind == "nominal") {
    machine = memory / 1024
    # The kernel reports a few percent less than the type's size: 7.6 GiB
    # of an 8 GiB machine, 3.75 GiB of a 4 GiB one. Before the build that
    # is estimated, from the lower of the two, so the plan promises no
    # more than the box gives.
    usable = int(memory * 0.93)
  } else {
    machine = nominal_gib(memory)
    usable = memory
  }
  sysmib = system_gib(machine) * 1024
  pool = usable - sysmib
  pool_gib = int(pool / 1024 * 10 + 0.5) / 10

  if (pool_gib < 1) {
    too_small = 1
    pool_gib = 1
  }

  # The most one person may be given: the pool less 5%, rounded down. One
  # person's maximum must lie below the pool's, or the pool runs out first
  # and the kernel cannot tell whose fault it was.
  one_gib = int(pool * 0.95 / 1024 * 10) / 10
  if (one_gib < 1) one_gib = 1

  figure("swap", swap, machine < 1 ? 1 : machine, 1, machine * 2, " GB")
  figure("user_swap", user_swap, 1, 1, V["swap"], " GB")
  rm = rec_memory_gib(machine, one_gib)
  figure("user_memory", user_memory, rm > one_gib ? one_gib : rm, 1, one_gib, " GB")
  rc = rec_cores(cores)
  figure("user_cores", user_cores, rc < 0.25 ? 0.25 : rc, 0.25, cores, "")

  # The swap area is whole GiB, and never more than its disk.
  swap_area = int(V["swap"])
  if (swap_disk != "" && swap_area > swap_disk + 0) swap_area = swap_disk + 0

  if (out == "plan") {
    if (too_small) {
      print "This machine is too small: after the memory reserved for the system, less than 1 GB is left for people."
      exit 0
    }
    about = kind == "nominal" ? "about " : ""
    printf "  %-34s %-30s %s\n", "", "Memory", "Cores"
    printf "  %-34s %-30s %s\n", "The machine" (type == "" ? "" : ", " type), num(machine) " GB (" about gb(usable) " usable)", num(cores)
    printf "  %-34s %-30s %s\n", "Reserved for the system", gb(sysmib), "priority, none set aside"
    printf "  %-34s %-30s %s\n", "Shared by people", about gb(pool), num(cores)
    printf "  %-34s %-30s %s\n", "The most one person can take", num(V["user_memory"]) " GB", num(V["user_cores"])
    print ""
    printf "  Swap: %s GB in all, and at most %s GB for one person.\n", num(swap_area), num(V["user_swap"])
    exit 0
  }

  print "machine_gib=" num(machine)
  print "cores=" num(cores)
  print "usable_mib=" usable
  print "system_mib=" sysmib
  print "pool_mib=" pool
  print "too_small=" (too_small ? "yes" : "no")
  print "swap_area_gib=" swap_area
  n = split("swap user_swap user_memory user_cores", names, " ")
  for (i = 1; i <= n; i++) {
    k = names[i]
    print k "=" num(V[k])
    print k "_is=" SET[k]
    print k "_recommended=" num(REC[k])
    print k "_range=" num(LO[k]) " to " num(HI[k])
    if (k in BAD) print "bad_" k "=" BAD[k]
  }
  print "user_memory_mib=" int(V["user_memory"] * 1024)
  print "user_swap_mib=" int(V["user_swap"] * 1024)
  print "user_cores_percent=" int(V["user_cores"] * 100 + 0.5)
}
