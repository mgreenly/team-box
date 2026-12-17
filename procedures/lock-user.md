# Lock a user

Shuts one user out of the box at once, for when an invite may have reached the wrong person, a user says their password stopped working before they joined, or a key may be in the wrong hands.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it does, and must be told to the admin first

- The user's password and every key they had stop working.
- Any invite they had pending ends.
- Every session they have open is ended, and every program they left running is stopped.
- Every browser signed in to the box's web pages as them is signed out, at its next request, and they can sign no browser in.
- Everything of theirs that runs by itself is stopped and stays stopped, across a restart of the box and a restore of it: their database, their web pages, their scheduled jobs and any service they set up. Their web address answers "not found" from that moment. A database is shut down in order, so nothing in it is lost.

Their home, their snapshots and their backups are kept, untouched. Nothing is deleted.

## 1. Lock

Ask the admin which user, then, after their go-ahead:

```sh
scripts/lock-user --profile NAME --user alex
```

The scripts refuse to lock the admin they connect as. Another admin does it, with `--as THEIR-NAME`.

## 2. Afterwards

To let the real person back in, invite them again with [add-user.md](add-user.md), and send the password and join block to them by routes you are sure of. Inviting them starts what they had running, as it was, before they have signed in; their web pages are public again from then.

`scripts/status` lists who is locked, under LOCKED.

If the account may have been used by someone else, the home may hold changes they made, including a key they added. Inviting again removes every key. To look for other changes, compare the home with a backup from before: [restore-user.md](restore-user.md) lists the backups, and can put the whole home back to a time before.
