# The box

Rules for the machine itself, its disks, homes and backups, with their reasons.

- **The box does not know it is on AWS.** No AWS CLI or SDK is installed, and it never calls Secrets Manager. There are two exceptions: the firewall rule below, and one root-only file, `/etc/team-box/backup.env`, holding the repository address and the backup password. *Why:* the box stays a plain Debian machine that could run elsewhere, and holds nothing that reaches further into the account. The link it fetches its files from and the link it reports ready to are plain web addresses to it.
- **Only root can reach the instance metadata address**, by a firewall rule set before any account exists. *Why:* the metadata service hands out the role's credentials and the first-boot data, which holds the backup password. No user who is not root may ever read either.
- **Credentials come from the instance role; no keys are on disk.** Static keys put in `backup.env` work in place of the role with nothing else changed, since restic reads them from its environment. Only the role is tested.
- **The box configures itself at first boot with cloud-init, with no manual steps.** *Why:* a rebuild must need nobody who knows how.
- **What the box itself runs on comes from Debian main only**: `btrfs-progs`, `btrbk`, `restic`, `nftables` for the firewall rule, `pwgen` for invite passwords, `acl` and `git` for the team folder, and Debian's generic kernel (`linux-image-arm64` or `linux-image-amd64`). The programs installed for people to use are another matter, and four of them come from their vendors: see [team.md](team.md). *Why:* nothing that protects a home depends on a vendor's repository being up or honest.
- **The data volume is btrfs, mounted outside `/home`, with a `home` subvolume mounted at `/home`.** *Why:* other folders can be sibling subvolumes, as the team folder is.
- **It is mounted by UUID without `nofail`.** *Why:* a missing data volume must stop the boot, not start a box with empty homes on the root disk.
- **Simple quotas are turned on when the filesystem is made.** *Why:* they only count data written afterwards. A limit is set per user only when one is given.
- **Each user's home is its own subvolume.** *Why:* it can be snapshotted, limited and replaced on its own.
- **The image's default `admin` account is never created.** *Why:* its home would sit hidden under the `/home` mount. The first admin is an ordinary user, made the same way as every other.
- **A user reads their own snapshots without root and cannot read anyone else's.** Each user's snapshots are in a folder only they can open.
- **Each backup reads from the snapshot, not the live home, at a path that is the same every run.** *Why:* the backup is consistent, and a changing path would make restic re-read every file. The snapshot is shown at `/home/<user>` inside a private mount namespace.
- **Backups leave out what can be rebuilt**, and any folder holding a `.nobackup` file. **`.git` is never left out.** Common names such as `build` and `dist` are not left out, because they can hold work that cannot be rebuilt.
- **The box's files are owned by root**, whatever owner they had where they were packed. *Why:* otherwise a user whose number matches could change what root runs.
