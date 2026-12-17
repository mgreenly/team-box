# Teardown

Destroys the machine, or everything. There are two levels, and the difference matters. Make sure the admin knows which one they are asking for.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Level 1 connects to the box for the last backup, so add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. Level 2 does not connect to the box. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## Level 1: destroy the machine

Removes the machine, its data volume and its swap disk. Keeps the backups, the backup password, the settings, the address and the DNS records, so the box can be brought back with [restore-box.md](restore-box.md), as it was at its last backup.

Use it to stop paying for a machine nobody is using, or to get rid of a broken one before restoring.

On a box that serves web pages, every user's pages stop being served, and ports 80 and 443 stay open with nothing behind them until the box is restored.

Tell the admin what is lost: the local snapshots, and anything the backups leave out, such as caches, dependency folders and folders marked `.nobackup`. What keeps costing money: the stored backups and the reserved address, a few dollars a month.

After the admin's go-ahead:

```sh
scripts/teardown --profile NAME --machine
```

It takes a last backup first, so nothing recent is lost. If that backup fails it stops and leaves the machine alone. If the machine is too broken to back up, and the admin accepts losing whatever changed since the last good backup, add `--no-final-backup`. `scripts/status` shows when the last good backups were.

## Level 2: destroy everything

Removes all of it: the machine, the data volume, **every backup, every version included**, the backup password, the settings, the address, the DNS records and the network. Nothing can be restored afterwards.

Say this to the admin in these plain words: every user's files and every backup of them will be gone for good.

Then ask the admin to type the name of the deployment. Pass exactly what they typed as `--confirm`. Do not fill it in for them and do not correct it; if it does not match, nothing is destroyed.

```sh
scripts/teardown --profile NAME --everything --confirm WHAT-THE-ADMIN-TYPED
```

No last backup is taken, since the backups are destroyed too, and the box does not have to be reachable or working.

It ends by looking through the account for anything still tagged with the deployment's name, and prints "Nothing tagged ... remains" when the account is clean. Show the admin that line. When the box had a name this account manages, it also looks in DNS for the box's record, the one for every name under it, and the one its certificate was proved with, and says none remains.

Two things outside AWS are left for people to tidy. If the admin pointed a domain name at the box themselves, that record now points at an address that is no longer theirs; tell them to remove it. And each person's computer still remembers the box; it does no harm.

If it lists things that remain, run the same command again. AWS sometimes needs a second pass. If they still remain, each line names one thing for the admin to remove in the AWS console.
