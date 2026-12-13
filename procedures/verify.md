# Verify

Proves that the box's protection really works, by doing it: with a test user and a known file, it restores from a snapshot, restores from the backups, then destroys the machine and rebuilds it from the account.

Run it after setup, and again whenever the admin wants proof.

## Tell the admin first

The third proof **destroys the machine and rebuilds it from the backups.** For about ten minutes the box is gone and everyone connected is cut off. A backup is taken right before, so no saved work is lost, and programs people left running are stopped. The local snapshots taken before the rebuild are gone with the old data volume: afterwards each user has one new snapshot and the history builds up again from there. The backups in S3 keep their full history.

On a box people are using, agree on a time, or leave the third proof out. The first two proofs disturb nobody.

The script makes the choice explicit. It runs only with one of:

- `--rebuild`: all three proofs. Pass it only after the admin has agreed to the machine being destroyed and rebuilt.
- `--skip-rebuild`: the first two proofs only.

## Run it

If the profile does not work, see [getting-ready.md](getting-ready.md).

```sh
scripts/verify --profile NAME --rebuild
```

Add `--region NAME` if the profile names none, `--deployment NAME` if the box is not called `team-box`, and `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it proves

1. **A user restores a file from a local snapshot, without root.** The test user copies the known file out of their own snapshot.
2. **A home is restored from S3 to a point before a change.** The known file is as it was, and a file made after that point is gone.
3. **The machine is destroyed and the box restored from the account alone.** Afterwards the users connect with no SSH warning, have the same user numbers and own their files, and the address is the same.

Along the way it checks the safeguards: a user who is not root cannot reach the instance's credentials, the backup password, the box's own files, or anyone else's home or snapshots; folders that are left out of backups are absent from S3 and present in snapshots, and `.git` is in both; and a delete made with the box's own credentials leaves the earlier version in the bucket.

Every check is made with the test user, `tbverify`. It ends by removing that user, with its home, snapshots and backups.

After a rebuild, run `scripts/status` with the same options. It lists every real user with a fresh snapshot and backup, which shows the admin that everyone's account and home came back, not only the test user's.

## Report

Every check prints `pass` or `FAIL`. Tell the admin the result of each of the three proofs.

- **"Verified: every check passed."** The box does what it promises.
- **Any FAIL:** tell the admin which, word for word. Do not rely on the backups until it is understood. Give the admin the whole output to keep; do not save it in this checkout.
- **The rebuild itself failed:** the message says so and what to do. The backups are untouched; follow [restore-box.md](restore-box.md).
