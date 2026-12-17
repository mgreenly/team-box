# Restore the box

Rebuilds the machine after it was destroyed or lost, from what the AWS account holds, and restores the users, every home and the team folder from the latest backup.

It needs only the AWS profile and the deployment name. Anyone with access to the account can do it, from a fresh copy of this repo, whether or not they ever had an account on the box.

## What comes back

- The same address, and the same name if there was one.
- Every user, with the same username, user number, groups and admin rights.
- Every home, and the team folder, as it was at its latest backup. Backups run hourly, so up to an hour of work before the loss can be missing. Folders the backup leaves out, such as caches, dependency folders and folders marked `.nobackup`, are not restored.
- The box's SSH identity, so nobody gets a warning when they connect.
- The limits: the swap area and each person's most memory, swap and cores, as at the last backup, on a machine of the size it last had. Every user lingers again, so what each had set to run starts by itself: their database, their web pages, their scheduled jobs, and the containers they run from a unit. Images are not in the backup: each such container pulls or builds its image again first, which can take some minutes, and finds its volumes with their data. A container someone started by hand is not running until they start it.
- On a box that serves web pages: the certificate it had, so no new one is asked for, and the front door. Every site that was on is served again.
- Who was locked. A locked user's home comes back, and nothing of theirs is started.

Invites do not come back. No password works on the restored box, and a user whose invite was still pending at the backup has to be invited again, with a new password. Any key they sent with the old password is removed, since it was never proven. `scripts/status` names them under INVITES.

Local snapshots do not come back. They lived on the lost data volume; new ones start with the rebuilt box. Nor do the contents of `/tmp`, `/var/tmp` and swap, which are never backed up, or the hourly record of memory and cores that status reads: it starts again.

## 1. Look first

If the profile does not work, see [getting-ready.md](getting-ready.md).

```sh
scripts/status --profile NAME
```

Add `--region NAME` if the profile names none, and `--deployment NAME` if the box is not called `team-box`. Status connects to the box when the machine is running; add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. `scripts/restore-box` itself does not connect and does not take it. `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

- "Machine: none": go on to step 2.
- "Machine: running": the box exists. Do not restore over it. If it is broken beyond use, tell the admin that the way forward is to destroy the machine with [teardown.md](teardown.md), which first tries to take a last backup, and then come back here.
- "There is no deployment named ...": the name, profile or region is wrong, or everything was destroyed. If everything was destroyed, there is nothing to restore from.

## 2. Ask the admin

Ask whether the person restoring has an account on the box. If not, they will have no way in afterwards, so ask for a username and their SSH public key and add `--admin-user NAME --admin-key FILE.pub` below. This adds them as an admin on the rebuilt box.

## 3. Restore

```sh
scripts/restore-box --profile NAME
```

It builds a new machine, data volume and swap disk, and the box restores itself from the backups before it reports ready. It restarts once on the way, into the kernel it runs. A small box takes about five minutes. A box with a lot of data takes as long as downloading that data does; let it run.

If it prints a note that this copy of the repo is a different version from the one that set the deployment up, tell the admin. The machine is built with the version in hand. That is normally fine and is how a box gets a newer version.

## 4. Check

```sh
scripts/status --profile NAME
```

Every user should be listed with a fresh snapshot and backup. Have a user connect and look at their files. On a box that serves web pages, WEB PAGES should say the front door is running and the certificate is good; if not, [status.md](status.md) says what to do.

If it lists users under INVITES whose invite ended with the restore, tell the admin who they are, and invite each again with [add-user.md](add-user.md).

## When it fails

The failed machine is removed and the backups are untouched, so it is safe to run again once the printed cause is fixed. To keep the failed machine for a look, add `--keep-failed`; destroy it with [teardown.md](teardown.md) before the next try.
