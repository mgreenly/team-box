# Verify

Proves that the box's protection really works, by doing it: with test users and a known file, it restores from a snapshot, restores from the backups, takes an invited user through joining, runs test users into their memory and core maximums, puts a test database back from a snapshot, publishes a test page on the web and fetches it, signs a browser in to a page kept for the box's users, then destroys the machine and rebuilds it from the account.

Run it after setup, and again whenever the admin wants proof.

## Tell the admin first

The last proof, the ninth, **destroys the machine and rebuilds it from the backups.** For about ten minutes the box is gone and everyone connected is cut off. A backup is taken right before, so no saved work is lost, and programs people left running are stopped. The local snapshots taken before the rebuild are gone with the old data volume: afterwards each user has one new snapshot and the history builds up again from there. The backups in S3 keep their full history.

The fourth proof keeps a core or more busy for half a minute, which people on the box may notice. With `--fill-pool` it also **fills the memory all users share until it runs out**: for about a minute the box is slow, and when the pool runs out the box ends the largest program running, which may be a real person's.

The sixth and seventh proofs put two test pages on the internet for a few minutes, at the test user's own name, `tbverify.<the box's name>`, one of them kept for signed-in users.

The eighth proof pulls two small images from Docker Hub, which counts against the allowance the box's address has there.

On a box people are using, agree on a time, or leave those parts out. The first three proofs and the fifth to the eighth disturb nobody.

The script makes the choice explicit. It runs only with one of:

- `--rebuild`: every proof. Pass it only after the admin has agreed to the machine being destroyed and rebuilt.
- `--skip-rebuild`: every proof but the last.

Add `--fill-pool` only after the admin has agreed to the pool being filled. On a new box, before people use it, both are safe and worth doing.

## Run it

If the profile does not work, see [getting-ready.md](getting-ready.md).

```sh
scripts/verify --profile NAME --rebuild
```

Add `--region NAME` if the profile names none, `--deployment NAME` if the box is not called `team-box`, and `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## What it proves

1. **A user restores a file from a local snapshot, without root.** The test user copies the known file out of their own snapshot.
2. **A home is restored from S3 to a point before a change.** The known file is as it was, and a file made after that point is gone.
3. **A new user joins by invite.** While the invite is pending, the password gives no shell, command, file transfer or forwarding, and other users still cannot sign in with a password. Something that is not a key is refused; a second key replaces the first; the first sign-in with the key ends the password. Inviting again replaces the password, and for a user with a key needs `--replace-keys` and removes that key. An invite that runs out takes its password and any unproven key with it. Locking a user ends their live session and stops their database, their own service and their own timer, the database shut down and not killed; they no longer linger, status lists them as locked, and their home and backups are kept. A new invite starts their services again.
4. **Memory and cores.** A test user's program that passes their most memory and swap is ended, at their own maximum; their other program and a second user's carry on. A test user who wants every core stays at their most cores, while a second user gets their share and an admin signs in. With `--fill-pool`, enough test users to want more than the pool and the swap together fill it: an admin signs in and works throughout, a backup finishes, one program is ended when the pool runs out, and status names it.
5. **A user's own database is put back from a snapshot, without root.** The whole cluster goes back to the snapshot and runs, and an undo brings back the one it replaced. One database is written out of the snapshot while the user's own cluster stays as it is, and loads into a new database.
6. **A user's own web pages are served over HTTPS at their own name.** Before the test user turns their server on they have none, and their name answers "not found", the same as a name that is nobody's. Then a page they publish is fetched from this computer at their name, with a certificate that is checked; the name is found through DNS; port 80 redirects; the box's own name is the sign-in page, and a name two levels down answers "not found"; the server listens on no network address, runs inside its owner's maximums, and is closed to other users; a configuration with a mistake is refused by `reload` while the page is still served; and after `disable` the name answers "not found" again. On a box that serves no web pages this proof instead checks that nothing answers on ports 80 and 443, and that there is no sign-in service.
7. **A page a user keeps for signed-in users is served to them and to nobody else.** The test user puts a page in `~/www/private/`. Fetched from this computer with no sign-in it is refused, and the visitor is sent to sign in; a script is told "not signed in". A second test user approves the code the sign-in page shows, from their SSH session, and the page is served to that browser; approve names the browser, its address and whose page it wants. The code is refused a second time, each cookie is refused where the other belongs, one user can neither see nor end another's sign-in, and an admin can do both. The service runs as an account of its own, listens on no network address, and its socket for the front door is closed to users. The sign-in is ended, and the page is refused again at the next request. Left out on a box that serves no web pages.
8. **A user builds and runs containers, with no root.** The box has no Docker daemon and no `docker` group. `docker` runs a container from an image named the short way and says nothing about Podman; data written to a named volume is read back by a new container, and is in the home while images are outside it; an image is built from a Dockerfile; a compose file runs; a container set to be always on runs under the user's own systemd, inside their ceilings; another user sees none of it; one quota covers the home and the images; and status shows it.
9. **The machine is destroyed and the box restored from the account alone.** Before it, locking a user ends the browser signed in as them and leaves another user's alone, and a locked user can sign none in. Afterwards the users connect with no SSH warning, have the same user numbers and own their files, and the address is the same. The test user's database is running with its data, started by nobody, and their page is served again with the certificate the box had before, so no new one was asked for. The sign-in service runs with nobody signed in: a browser signed in before the rebuild is refused, and a new sign-in works. The test user's always-on container pulled its image again and runs with its volume's data, started by nobody; the sub-user-ids are the same and a volume's files have the owner they had; each user's place for containers is back with its links into the home, under their quota. A user who was locked before the rebuild has their home back and nothing running. No password works, and status names the user whose invite was pending. The limits, the kernel, swap and `/tmp` are as before.

Along the way it checks the safeguards: a user who is not root cannot reach the instance's credentials, the backup password, the box's own files, or anyone else's home or snapshots; folders that are left out of backups are absent from S3 and present in snapshots, and `.git` is in both; a delete made with the box's own credentials leaves the earlier version in the bucket; the box runs the generic kernel with its compressed swap cache, and swap; a user has their maximums and lingers; `/tmp` and `/var/tmp` are on the data volume; a user can write nowhere on the root disk; and neither `systemd-oomd` nor cron is installed.

It checks a database of one's own: the test user has none until they turn one on, which they do without root; `psql` with nothing after it connects; it listens on no network address; another user can open neither its socket nor its files; it is in the snapshot and the backup; status lists it; and its owner turns it off and on with the data kept. The second proof also finds the database running after the restore, with the row it held at the chosen time, and the web server running with the page as it was then.

It also checks the team folder and the programs: the test user is on the team and has their starting files; a file they make in `/srv/team` can be changed by another member, is in the folder's snapshot and in its backup, and is back after the rebuild; a shared repository can be made and pushed to; and Claude Code, Node, Rex, Codex, the browser, the compilers and git are installed, before and after the rebuild.

Every check is made with test users: `tbverify`, `tbinvite`, and `tbload1` and on. It ends by removing them, with their homes, snapshots and backups. The one file it made in the team folder, `data/team-box-verify.txt`, is deleted; copies stay in that folder's snapshots and backups until they age out. The invited user's password is typed by a helper program, so nobody has to.

After a rebuild, run `scripts/status` with the same options. It lists every real user with a fresh snapshot and backup, which shows the admin that everyone's account and home came back, not only the test user's.

## Report

Every check prints `pass` or `FAIL`. Tell the admin the result of each proof, with the times it printed: how long a program took to be ended, and how slow the admin's sign-ins were while the pool was full.

- **"Verified: every check passed."** The box does what it promises.
- **Any FAIL:** tell the admin which, word for word. Do not rely on the backups until it is understood. Give the admin the whole output to keep; do not save it in this checkout.
- **The rebuild itself failed:** the message says so and what to do. The backups are untouched; follow [restore-box.md](restore-box.md).
