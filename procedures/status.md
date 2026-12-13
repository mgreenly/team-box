# Status

Shows how a deployment is doing. Changes nothing.

```sh
scripts/status --profile NAME
```

Add `--region NAME` if the profile names none, and `--deployment NAME` if the box is not called `team-box`, and `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it shows

- The account, region and address, and the version of this repo that set the deployment up and that built the machine.
- Whether the machine exists.
- For every user: when their latest local snapshot and their latest backup to S3 were taken, in UTC, not the admin's local time. The line "(users and keys)" is the backup of what a rebuild needs to recreate the users.

Both run every hour. Anything older than two hours is marked OVERDUE.

## What to tell the admin

- **Everything "ok":** the box is backing up as it should.
- **"Machine: none":** the machine was destroyed or lost; the backups are kept. Bring it back with [restore-box.md](restore-box.md).
- **Something OVERDUE:** run a backup now and read what it says:

  ```sh
  scripts/backup-now --profile NAME
  ```

  If it succeeds, status will be clean again. If it fails, its message is the cause. The usual ones are a full data volume and a box that cannot reach S3. Tell the admin what it said. Backups failing is urgent: until it is fixed, new work is protected only by the local snapshots.
- **It cannot connect:** its message says what to check: the SSH key on this computer, the admin name (`--as NAME`), and the range of addresses allowed to connect.

`scripts/backup-now` is also the way to take a snapshot and backup at any moment, such as right before risky work.
