---
name: team-box
description: Look after my own home, and the team's shared folder, on this shared computer. Use when the user asks about snapshots or backups of their files, wants a deleted or changed file or folder back, in their home or in the team folder /srv/team, asks how much space they use or what their quota is, wants a folder left out of backups, asks why a program was ended or is slow, how much memory or how many cores they may use, how to keep a job running or schedule one, asks for a database, PostgreSQL or psql, wants their own database turned on or off, to connect to it, to get it or one database in it back from a snapshot, or to delete it, wants to sign in from another computer or to add, list or remove an SSH key, or asks for something only the admin can do, such as a new account, a bigger quota, or a new invite after losing their SSH key.
---

# My home on this computer

This computer is shared. Each person has a home folder, and the computer keeps the past of every home in two places:

- **Snapshots**, on this computer. One is taken every hour. They are kept hourly for 48 hours, daily for 14 days and weekly for 8 weeks. You can read your own, and only your own.
- **Backups**, away from this computer. One is made every hour from the snapshot. Only the admin can restore from them.

A person can also turn on a database of their own, which lives in their home and is kept the same way. See "My own database". And a web server of their own, with an address on the internet: that has a skill of its own, `team-box-web`. And containers, with the `docker` commands: that has a skill of its own too, `team-box-containers`.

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

This shows the space counted against you and your quota, `none` when there is no limit. It is refreshed every ten minutes. The space is your home together with your images and containers, which are kept outside the home; the second line says how much of it they are, and the `team-box-containers` skill says how to free it.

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

## My own database

Each person can have a PostgreSQL server of their own. **Nobody has one until they turn it on**, and turning it on needs no admin. It is theirs alone: they are its superuser and make and drop databases in it freely, and nobody else on this computer can connect to it or see its files. It listens on no network address.

One command does everything, as the user, with no `sudo`. Start here:

```sh
team-box-db status
```

It says whether they have one, whether it runs, whether it starts at boot, and the space it takes.

### Turn it on

```sh
team-box-db enable
```

The first time, this makes the server's data, in `~/.local/share/team-box/postgres`, with one database in it named after the user. Every time, it starts the server and sets it to start whenever this computer does. It keeps running after the user signs out.

Before turning it on for someone who has none, say what it costs: it runs all the time and takes 20–40 MB of their memory when idle, and its data counts against their quota. Then do it; it is their decision and nobody else's.

### Connect

```sh
psql
```

With nothing after it, `psql` connects to the user's own server, as them, to the database with their name. No password, host or port is needed. The same holds for `createdb`, `dropdb`, `pg_dump` and any program built on PostgreSQL's library:

```sh
createdb shop
psql -d shop -c 'select 1'
```

A program that wants a connection address can use `postgresql:///shop`.

This works because `PGHOST` names the folder that holds the server's socket, `/run/user/<their number>/postgresql`. If `psql` cannot find the socket, either the server is not running (`team-box-db status`) or `PGHOST` is not set where the command ran. Set it with:

```sh
export PGHOST=$XDG_RUNTIME_DIR/postgresql
```

To use it from the user's own computer, forward its socket through SSH; that is the only way in from outside. On their computer, with their number from `id -u` on this one:

```sh
ssh -N -L 5433:/run/user/1001/postgresql/.s.PGSQL.5432 alex@this-computer
```

While that runs, `psql -h localhost -p 5433 -U alex` on their computer reaches it, with no password.

The server's log is read with `journalctl --user -u team-box-postgres -n 50`.

Its settings are in `~/.local/share/team-box/postgres/postgresql.conf`, the user's to change. It starts with a small memory setting, `shared_buffers = 32MB`, so that everyone's fits; a large database that is slow may want more. A change takes effect after `team-box-db disable` and `team-box-db enable`. Two things cannot be changed there: where the socket is, and that no network address is used.

### Turn it off

```sh
team-box-db disable
```

This stops the server and stops it starting at boot. All the data is kept, and `team-box-db enable` brings it back as it was. Turn it off when it is not needed: a stopped one takes no memory.

### Get it back from a snapshot

The hourly snapshots and backups of the home hold the database with everything else, and nothing has to be done for that. A database is not restored like a file, though. Never copy files out of a snapshot into the server's folder: three things must hold, and the command sees to all of them.

- The server is stopped while its folder is replaced.
- The folder comes whole from one snapshot, never some files from one and some from another.
- The PostgreSQL major version is the one that made it.

Find the snapshot first; the names are the ones under "List my snapshots":

```sh
ls -d /data/snapshots/$USER/*/.local/share/team-box/postgres
```

**Everything, as it was then.** Every database in the server goes back to that snapshot, and what was written since is no longer in it:

```sh
team-box-db restore alex.20260131T1400
```

The server it replaced is kept aside. Have the user look, then run exactly one of these:

```sh
team-box-db restore --confirm    # the restore is right: delete what was kept aside
team-box-db restore --undo       # the restore is wrong: put back what was kept aside
```

**One database, with the rest left alone.** This writes that database, as it was in the snapshot, to a file in the current folder, and does not touch the running server:

```sh
team-box-db extract alex.20260131T1400 shop
```

It prints the file's name and the command that loads it into a new database beside the current one, such as `shop_restored`. Let the user compare the two, and copy across or rename what they need. Prefer this to a whole restore whenever only one database, table or row is wanted.

Older than the oldest snapshot: the admin restores the whole home from the backups, and the database goes back with it.

### Delete it

```sh
team-box-db destroy --yes
```

This stops the server and deletes every database in it. Run it only when the user has said, in words, that they want all of it gone; `team-box-db disable` is what they want if they only mean to stop it. The snapshots made so far still hold it for up to 8 weeks, so `team-box-db restore` can bring it back, and for the same reason its space stays counted against the quota until they age out.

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
- Locked out by the admin: no key works, and everything the user had running was stopped, their database and web pages included. Nothing is lost. When the admin invites them again, it all starts as it was.
- No working SSH key left: every computer with one is lost or broken. The user asks the admin to invite them again: they get a new password and join block, as when they first joined, and every old key stops working. While one key still works, a new computer needs no admin; see above.
- A bigger quota, or help when the quota is full.
- A database from a backup older than the oldest snapshot, which comes back only with the whole home; a PostgreSQL extension that is not installed; or a database server shared between people, which this computer does not have.
- A higher ceiling on memory, swap or cores. It applies to everyone, so say why it is needed.
- Software that has to be installed for everyone. A program the team wrote can go in `/srv/team/bin` without the admin.
- Putting the whole team folder back to an earlier point in time. No procedure does it yet; files are copied back from its snapshots, as above.
- Anything that asks for `sudo` or a password.
