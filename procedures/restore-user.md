# Restore a user

Puts one user's whole home back to how it was at an earlier time, from the backups in S3.

Use this when a home has to go back as a whole. For one file or folder from the last 8 weeks, the user can copy it out of their own snapshots, without the admin; the guide in their home explains how.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it does, and must be told to the admin first

The home becomes exactly what it was at the chosen backup. **Everything the user created or changed after that moment is gone from their home.** The home being replaced is not deleted: it is kept aside until the admin confirms the restore or undoes it.

That includes the user's SSH keys, which live in their home. A key added after the chosen time stops working, and a key removed after it works again. If the user cannot sign in after a restore, invite them again with [add-user.md](add-user.md). The further back the restore goes, the more of this there is: the admin chooses the time knowing it.

Backups leave out what can be rebuilt, such as caches and dependency folders, and any folder the user marked with a `.nobackup` file. Those come back empty or not at all.

## 1. Choose the time

Ask the admin which user, and when the home was last right. List what exists:

```sh
scripts/restore-user --profile NAME --user alex --list
```

Times are in UTC. There is one backup an hour for the last day, then daily for 14 days, weekly for 8 weeks and monthly for a year. Agree on a time with the admin; the restore uses the latest backup at or before it.

## 2. Have the user log out

Programs in the user's SSH sessions keep seeing the old home. Ask them to log out before the restore and back in after.

What the user left running in the background is handled by the restore itself: it stops their own services, their database, their containers and their scheduled jobs among them, before it swaps the home, and starts them again after. A container's named volumes go back with the home; its image is not touched. A container started by hand, not from a unit or by a compose project's unit, is stopped and stays stopped. If the user has a database, tell the admin it goes back with the home, to what it held at the chosen backup. A user who wants only their database back, from the last 8 weeks, does that themselves with `team-box-db restore`; the guide in their home explains how.

## 3. Restore

```sh
scripts/restore-user --profile NAME --user alex --time 2026-01-31T14:30
```

Leave `--time` out to use the latest backup.

## 4. Check, then confirm or undo

Have the user log in and look. Then run exactly one of:

```sh
scripts/restore-user --profile NAME --user alex --confirm
```

The restore is right. This deletes the home that was kept aside. Do it only when the admin says so: after this the replaced home cannot be brought back.

```sh
scripts/restore-user --profile NAME --user alex --undo
```

The restore is wrong. This puts the replaced home back and discards the restored one. Another time can then be tried from step 3.

A second restore of the same user is refused until the first is confirmed or undone. The kept home takes space on the data volume until then.
