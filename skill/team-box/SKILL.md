---
name: team-box
description: Look after my own home, and the team's shared folder, on this shared computer. Use when the user asks about snapshots or backups of their files, wants a deleted or changed file or folder back, in their home or in the team folder /srv/team, asks how much space they use or what their quota is, wants a folder left out of backups, asks why a program was ended or is slow, how much memory or how many cores they may use, how to keep a job running or schedule one, wants to sign in from another computer or to add, list or remove an SSH key, or asks for something only the admin can do, such as a new account, a bigger quota, or a new invite after losing their SSH key.
---

# My home on this computer

This computer is shared. Each person has a home folder, and the computer keeps the past of every home in two places:

- **Snapshots**, on this computer. One is taken every hour. They are kept hourly for 48 hours, daily for 14 days and weekly for 8 weeks. You can read your own, and only your own.
- **Backups**, away from this computer. One is made every hour from the snapshot. Only the admin can restore from them.

Everything below runs as the user, with no `sudo`. If a step seems to need `sudo`, stop: it is the admin's to do. See the last section.

## List my snapshots

```sh
ls /data/snapshots/$USER/
```

Each entry is the whole home as it was at that moment. The name ends in the date and time, in UTC: `alex.20260131T1400` is 31 January 2026 at 14:00. A second snapshot in the same minute ends in `_1`.

To find which snapshots hold a file, and how it changed:

```sh
ls -l /data/snapshots/$USER/*/path/to/file
```

## Restore a file or folder from a snapshot

Snapshots cannot be changed. Restoring means copying out of one.

1. Find the snapshot to copy from. Compare with what is there now before overwriting anything:

   ```sh
   diff /data/snapshots/$USER/alex.20260131T1400/notes/plan.md ~/notes/plan.md
   ```

2. Copy it back, keeping dates and permissions. A file:

   ```sh
   cp -a /data/snapshots/$USER/alex.20260131T1400/notes/plan.md ~/notes/plan.md
   ```

   A folder, put beside the current one so nothing is overwritten:

   ```sh
   cp -a /data/snapshots/$USER/alex.20260131T1400/notes ~/notes.restored
   ```

When the current file or folder still exists, restore beside it and let the user choose, unless they asked for it to be replaced.

If what they need is older than the oldest snapshot, or the whole home has to go back to an earlier point, the admin can restore it from the backups. Say so.

## The team folder

`/srv/team` is shared by everyone on this computer: you are all in the group `team`, and each of you can read and change everything in it. Its own `AGENTS.md` says how the team uses it.

It is protected like a home. Its snapshots are in `/data/snapshots/team/`, readable by everyone on the team, named and kept like yours, and restoring from one is the same copy:

```sh
ls /data/snapshots/team/
cp -a /data/snapshots/team/team.20260131T1400/data/prices.csv /srv/team/data/prices.csv
```

Other people use the folder too, so restore beside the current file and say what you did, unless the user asked for it to be replaced. A folder there is left out of backups the same way, with a `.nobackup` file. It has no quota.

## Show my quota and what holds the space

```sh
cat /var/lib/team-box/usage/$USER
```

This shows the space counted against you and your quota, `none` when there is no limit. It is refreshed every ten minutes.

To see what holds the space:

```sh
du -xh --max-depth=1 ~ | sort -h | tail -n 15
```

Then go into the largest folder and repeat.

Space you free by deleting files stays counted while a snapshot still holds them, for up to 8 weeks. Deleting therefore does not bring the figure down at once. If someone is stuck at their quota, the admin has to help.

## Leave a folder out of backups

Put an empty file named `.nobackup` in it:

```sh
touch ~/big-downloads/.nobackup
```

From the next hourly run the folder and everything in it are left out of the backups. Snapshots on this computer still hold it. Remove the file to have the folder backed up again.

Some folders are already left out because they can be rebuilt: caches, `node_modules`, Python virtual environments and similar. The list is in `/etc/team-box/excludes`. `.git` folders are always backed up.

Leave out only what can be made again. If this computer is lost, a folder left out is gone.

## Memory, cores and programs that were ended

Everyone shares this computer's memory and cores, with a ceiling on what one person can have: the most memory, swap and cores. Nothing is reserved for anyone; the ceiling stops one person's runaway program from costing everyone else. To see your own ceilings and use:

```sh
d=/sys/fs/cgroup/user.slice/user-$(id -u).slice
echo "memory: $(cat $d/memory.current) of $(cat $d/memory.max) bytes, peak $(cat $d/memory.peak)"
echo "swap:   $(cat $d/memory.swap.current) of $(cat $d/memory.swap.max) bytes"
echo "cores:  $(cut -d' ' -f1 $d/cpu.max) of every $(cut -d' ' -f2 $d/cpu.max) microseconds"
grep oom_kill $d/memory.events
```

- **A program ended with "Killed", or exit code 137,** most likely passed your memory and swap ceiling: the computer ends your largest program, and nobody else's. `oom_kill` above counts them. Use less memory at once, such as fewer parallel jobs, or ask the admin for a higher ceiling.
- **Work slower than it should be** may be at your cores ceiling: it is slowed, never ended. Idle programs of yours may also have been moved to swap, and take a few seconds to wake.
- Files in `/tmp` and `/var/tmp` are on disk, shared by everyone, and are not backed up. Files in `/dev/shm` count as your memory until you delete them.

## Keep a job running, or schedule one

Programs you leave running carry on after you sign out, under your own ceilings. There is no cron. To schedule a job, use a systemd timer of your own, which runs while you are away:

```sh
systemd-run --user --on-calendar=daily --unit=nightly-report /home/$USER/bin/report
systemctl --user list-timers
```

## Sign in from another computer

Each computer the user connects from has its own key. The keys that may sign in as them are the lines of `~/.ssh/authorized_keys`, one public key a line, and that file is theirs to change. Nothing else is read.

To add a computer:

1. On the new computer, make a key, and show its public half. Never copy a private key from one computer to another.

   ```sh
   ssh-keygen -t ed25519
   cat ~/.ssh/id_ed25519.pub
   ```

2. On this computer, in a session that already works, add that one line. Check it is a public key first: it starts with `ssh-ed25519` or another key type, and is one line.

   ```sh
   echo 'ssh-ed25519 AAAA... name-of-the-new-computer' >> ~/.ssh/authorized_keys
   ```

3. Sign in from the new computer before closing the session that works.

To see the keys, with the name at the end of each line saying which computer it is:

```sh
ssh-keygen -l -f ~/.ssh/authorized_keys
```

To remove one, delete its line from the file. A computer that was lost or given away should have its line removed. Never remove the last line, or the one for the computer in use: with no working key left, only the admin can let the user back in.

## When it needs the admin

These need the admin. Tell the user plainly, and say what to ask for:

- Restoring the whole home to an earlier point in time, or anything older than the oldest snapshot.
- A new account, or admin rights.
- No working SSH key left: every computer with one is lost or broken. The user asks the admin to invite them again: they get a new password and join block, as when they first joined, and every old key stops working. While one key still works, a new computer needs no admin; see above.
- A bigger quota, or help when the quota is full.
- A higher ceiling on memory, swap or cores. It applies to everyone, so say why it is needed.
- Software that has to be installed for everyone. A program the team wrote can go in `/srv/team/bin` without the admin.
- Putting the whole team folder back to an earlier point in time. No procedure does it yet; files are copied back from its snapshots, as above.
- Anything that asks for `sudo` or a password.
