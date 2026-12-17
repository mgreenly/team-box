# Status

Shows how a deployment is doing: its backups, and whether its size and limits are right for the people using it. Changes nothing.

```sh
scripts/status --profile NAME
```

Add `--region NAME` if the profile names none, and `--deployment NAME` if the box is not called `team-box`, and `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. Memory, swap and cores cover the last 7 days; `--days N` shows up to 30. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it shows

- The account, region and address, and the version of this repo that set the deployment up and that built the machine.
- Whether the machine exists, and its instance type.
- For every user: when their latest local snapshot and their latest backup to S3 were taken, in UTC, not the admin's local time. The line "(team folder)" is the same for the folder everyone shares, and "(users and keys)" is the backup of what a rebuild needs to recreate the users.

Both run every hour. Anything older than two hours is marked OVERDUE.

- Under INVITES, when there are any: each invite still waiting for its user's key, with the time left, and each user whose invite was ended by a restore of the box. A user just invited has no snapshot or backup yet, so their line is OVERDUE until the next hourly run.

- Under LOCKED, when there are any: each user who was locked out with [lock-user.md](lock-user.md). Nothing of theirs runs until they are invited again.

- Under DATABASES, when there are any: each user who has a PostgreSQL database of their own, and whether it is running. A user turns theirs on and off themselves, so "stopped" is their choice and needs nothing done.

- Under CONTAINERS, when anyone uses them: how much each user's images and containers take, outside the backup and inside their quota, and how many containers they have running. A warning names a user whose volumes would be made outside their home, and so outside the backup: [docs/containers.md](../docs/containers.md) says how that comes about, and the data there is the user's to move.

- Under WEB PAGES: whether the box serves web pages. If it does: the address each user has, whether the front door is running, the certificate's last day, whether the sign-in service answers and how many browsers each user has signed in, and each user who has set a web server up, with whether it is running. A user turns theirs on and off themselves, so "stopped" is their choice.

Under MEMORY AND CORES, over the period:

- **Reserved for the system**: the system's reserve, against what the system is using now.
- **Shared by people**: the pool, how much of it is in use now and at the peak, and how many times it ran out.
- **Swap**: in use now and at the peak.
- **Memory pressure**: how much of the last minute and the last five people's programs spent waiting for memory, and the seconds in all over the period. With swap on disk, a box that is too small gets slow before it ends programs, so this and swap are the first signs.
- **A line for each person**: memory now, at the peak and their most; swap the same; how many of their programs were ended for memory; and how long their work was held back at their most cores.
- **Programs ended for memory**, with whose and why: at their own maximum, because the pool ran out, or because the whole machine did.

These come from a record the box makes every hour, so a peak or an ended program is still shown after the person signed out, and after a restart as of the last hourly reading. The record keeps 30 days, lives on the box, and is not backed up: a restored box starts a new one.

## What to tell the admin

- **Everything "ok":** the box is backing up as it should.
- **"Machine: none":** the machine was destroyed or lost; the backups are kept. Bring it back with [restore-box.md](restore-box.md).
- **Something OVERDUE:** run a backup now and read what it says:

  ```sh
  scripts/backup-now --profile NAME
  ```

  If it succeeds, status will be clean again. If it fails, its message is the cause. The usual ones are a full data volume and a box that cannot reach S3. Tell the admin what it said. Backups failing is urgent: until it is fixed, new work is protected only by the local snapshots.
- **"the last run that installs and updates the programs failed":** one of Claude Code, Node, Rex or Codex could not be installed or updated, most often because its vendor's site could not be reached. Nobody's files are at risk, and the run tries again every day. If the line is still there the next day, connect as an admin and read `sudo journalctl -u team-box-programs.service`, which names the program and the reason.
- **"security updates were applied and need a restart":** Debian installed a new kernel, and the box runs the old one until it is restarted. Everyone is told at sign-in. A restart ends everyone's sessions and stops their programs, so agree a moment with the team; then an admin connects and runs `sudo reboot`. The box is back within a few minutes, and the line is gone.
- **"the last daily run of Debian's security updates failed":** nobody's files are at risk, and the run tries again the next day. If the line is still there then, connect as an admin and read `sudo journalctl -u apt-daily-upgrade.service`.
- **"the front door NOT RUNNING" or "the certificate NONE YET":** nobody's pages are being served. The box tries by itself every hour. To try now and see the reason, connect as an admin and run `sudo team-box-front`. The usual reasons are that Let's Encrypt could not be reached, or that it has given this name as many certificates as it allows in one week, which passes by itself. Nobody's files are at risk.
- **"the certificate ... SHOULD HAVE BEEN RENEWED" or "ENDED":** the box renews it by itself about 30 days before its last day, and that has been failing. Connect as an admin and read `sudo journalctl -u certbot.service`, then try with `sudo certbot renew`. Once it has ended, browsers refuse every page on the box.
- **"sign-in NOT RUNNING":** the pages people keep for the box's users open for nobody, and nobody can sign in; public pages are served as before. The service is started by the first request, so this means it fails to start. Connect as an admin and read `sudo journalctl -u team-box-signin.service`. Nobody's files are at risk.
- **"sign-in running; signed-in browsers: ..."** shows how many browsers each user has signed in to the web pages. To end a user's, connect as an admin and run `sudo team-box-web sessions end --all --user NAME`; locking a user does it too.
- **"a test certificate":** the box was set up for testing this repo, and browsers refuse its pages. A box for real use is set up without `--test-certificate`.
- **A user under LOCKED:** nothing to do unless they should be let back in; then invite them again with [add-user.md](add-user.md).
- **An invite "waiting for their key":** the user has not finished joining. If time is short, remind them; if it ran out, invite them again with [add-user.md](add-user.md).
- **"their invite ended when the box was restored":** invite them again with [add-user.md](add-user.md).
- **It cannot connect:** its message says what to check: the SSH key on this computer, the admin name (`--as NAME`), and the range of addresses allowed to connect.

### Tuning from what it shows

Every figure from setup is a best guess. Status is what tells whether it was a good one. Look at the last week or two with the admin:

- **One person often at their memory maximum and losing programs**, while the pool has room: raise their maximum with [limits.md](limits.md). It applies to everyone.
- **Maximums nobody comes near**: they can come down, so one runaway program costs less.
- **Swap near full, pressure often above a few percent, or the pool running out**: the machine is too small for how many people work at the same time. Move it to a bigger one with [resize.md](resize.md).
- **Someone often held back at their most cores** while the box is otherwise quiet: raise their most cores with [limits.md](limits.md).
- **Idle people slow to come back, or often at their swap maximum**: the swap figures can move, with [limits.md](limits.md) for one person's and [resize.md](resize.md) for the area.
- **A pool that stays mostly empty**: a smaller machine would do; see [resize.md](resize.md).

`scripts/backup-now` is also the way to take a snapshot and backup at any moment, such as right before risky work.
