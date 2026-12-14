# team-box

A repo an agent follows to stand up, operate and restore a multi-user Linux box on AWS, with point-in-time backup of every home. An admin clones it, points an agent at it and answers a few questions.

Its one function is that. Other AWS setups, and anything about what people do on the box, do not belong in it.

## If you are the agent helping an admin

The admin may be only minimally technical. Ask in plain words, one thing at a time, and explain what each answer is for. Find the procedure for what they want and follow it from start to finish.

| The admin wants | Procedure |
| --- | --- |
| To prepare their computer: AWS profile, SSH key | [procedures/getting-ready.md](procedures/getting-ready.md) |
| A new box | [procedures/setup.md](procedures/setup.md) |
| An account for another person, or a new invite for one who lost their key | [procedures/add-user.md](procedures/add-user.md) |
| A user shut out at once | [procedures/lock-user.md](procedures/lock-user.md) |
| One user's home put back to an earlier time | [procedures/restore-user.md](procedures/restore-user.md) |
| The box back after the machine was destroyed or lost | [procedures/restore-box.md](procedures/restore-box.md) |
| To know whether backups are running | [procedures/status.md](procedures/status.md) |
| Proof that backup and restore work | [procedures/verify.md](procedures/verify.md) |
| To destroy the machine, or everything | [procedures/teardown.md](procedures/teardown.md) |

How to work:

- **Run the scripts; do not improvise.** Never create, change or delete anything in AWS or on the box by hand, and never edit the scripts or templates to get past a problem. The same answers must give the same box.
- **Ask before anything is built or destroyed.** The procedures say where. Show what a script printed, and wait for the admin's go-ahead.
- **When a script stops**, it prints a "Problem" and a "What to do". Tell the admin both in plain words, then do what it says.
- **Write nothing about a deployment into this checkout**: no addresses, passwords or notes. Everything a deployment needs is in the AWS account. The one exception is `.team-box.local`, which the scripts write themselves: it holds the profile, region and deployment name, so later sessions can leave those options out. Never write it by hand.
- **The backup password is shown once**, at the end of setup. Pass it to the admin and do not store it anywhere.
- **An invite's password is shown once**, by add-user. Pass it to the admin with the join block, and do not store either.

What the admin's computer needs: `bash`, `git`, `ssh` and AWS CLI version 2. Linux, macOS, or Windows inside WSL.

## What a box is

One Debian 13 machine in its own small network, reached by SSH only, with a fixed address. Every user's home is its own btrfs subvolume on a separate encrypted data volume.

Each home is protected twice:

- **Local snapshots**, hourly, kept hourly for 48 hours, daily for 14 days and weekly for 8 weeks. A user reads their own without root, to get back a file or folder.
- **Backups to S3**, hourly, with restic, kept hourly for 24 hours, daily for 14 days, weekly for 8 weeks and monthly for 12 months. The admin restores a whole home to a point in time from these. They also hold the users, groups, password hashes and SSH host keys, so a lost machine can be rebuilt exactly.

Every snapshot and backup from the last day is kept too, so one started by hand is not dropped by the next hourly run.

A user joins by invite. The admin runs add-user and sends the user two things separately: a temporary password, and a join block of instructions for the user's AI agent. The agent makes the user a key; the user sends its public half with the password; the first sign-in with the key ends the password. Until then the password gets nothing but that one step, and the invite ends by itself after 24 hours. [procedures/add-user.md](procedures/add-user.md) explains it for the admin.

## Layout

- `procedures/`: one document per procedure, followed from start to finish.
- `scripts/`: what the procedures run, on the admin's computer. Bash and the AWS CLI. `lib.sh` is shared.
- `templates/`: the two CloudFormation templates, and the join block's text. `base.yaml` is everything that outlives the machine; `machine.yaml` is the machine and its data volume; `join.md` is what add-user fills in for an invited user's agent.
- `box/`: the files that run on the box. `provision` runs once at first boot; `sbin/` holds the commands, `systemd/` the timers, `etc/excludes` what backups leave out.
- `skill/team-box/`: the guide each user gets in their home, written to the Agent Skills standard.
- `tools/`: for people changing this repo, not for admins.

How a build goes: `scripts/setup` creates the base stack, uploads `box/` and `skill/` to the bucket, and creates the machine stack. The machine's cloud-init fetches those files through a link that expires within the hour, runs `box/provision`, and reports back; the stack completes only when the box says it is ready. `scripts/restore-box` creates the machine stack again in restore mode, and `provision` restores the users and homes from the backups before it reports ready.

On the box: the data volume is mounted at `/data`, with the `home` subvolume mounted at `/home`. Snapshots are in `/data/snapshots/<user>/`. Homes kept aside by a restore are in `/data/replaced/`. Pending invites are files in `/etc/team-box/invites/`, each holding its deadline; a user with a pending invite is in the group `team-box-invited`, which the fixed sshd rule in `/etc/ssh/sshd_config.d/team-box-invites.conf` (from `box/etc/sshd-invites.conf`) matches; `team-box-enrol` runs in place of a shell for an invited user, and `team-box-invites` ends invites that ran out, every five minutes and at boot. One hourly run, `team-box-backup`, takes the snapshots, backs each up from its snapshot, backs up the user records, and applies retention.

## Rules, and why

**The repo**

- **The repo is public, and nothing sensitive or personal goes in it**: no account ids, profile names, real domains, addresses, usernames, keys, passwords or machine names, in files, examples, tests or commit messages. Examples use made-up names. *Why:* an admin must be able to clone it with no account or invitation, so everyone can read all of it, history included.
- **Before every push, the whole history to be pushed is checked for sensitive content**, with `tools/check-push`. A finding stops the push until the history is clean. *Why:* a pushed commit cannot be taken back.
- **The repo holds no state.** Nothing about a deployment is written into the checkout beyond how to reach it (the next rule). *Why:* a fresh clone and an AWS profile must be enough to operate or restore any deployment, by anyone with access to the account.
- **The checkout remembers how to reach one deployment, and nothing about it.** Once a script finds a deployment, it writes the profile, region and deployment name to `.team-box.local`, which git ignores; later scripts use them for options left out, and options given win. Destroying everything of that deployment removes the file. *Why:* a later session should not have to ask again for what it needs to reach the account. Those three are enough: everything else is read from the account, and an SSH key kept outside `~/.ssh/` belongs in the admin's own `~/.ssh/config`.
- **Scripts and templates do the work; no procedure has the agent improvise infrastructure.** *Why:* the same inputs must give the same box, every time, for an admin who cannot check the result themselves.
- **Every failure says in plain words what to do next.** Scripts stop through `die` with a problem and a next step. *Why:* the admin may be only minimally technical, and neither message alone is enough for them.
- **AWS resources are created with CloudFormation, and scripts are bash with the AWS CLI.** *Why:* CloudFormation keeps its state in the account, not the checkout, and bash with the CLI needs nothing else installed. The scripts stay within what macOS's old bash can run.
- **Everything is tagged `team-box-deployment=<name>` and named after the deployment.** *Why:* one account can hold several boxes, and teardown can prove nothing of one is left.
- **The AWS profile is used only on the admin's computer.** It is never copied to the box.

**The AWS side**

- **The image is looked up, never a hard-coded id**: Debian's own public parameter for the current Debian 13 image. *Why:* image ids differ by region and go stale.
- **The machine gets its own network.** *Why:* nothing may depend on what the account already has.
- **The address is an Elastic IP on a network interface that outlives the machine.** *Why:* the address survives a rebuild, and the machine has it from the first moment of boot instead of changing address mid-setup.
- **The bucket is private and versioned, with no Object Lock, and hidden versions are removed after 30 days.** *Why:* versioning makes deletes recoverable; Object Lock would make a complete teardown impossible.
- **The box's role may read, write and delete objects in the backup repository, may not delete object versions, and can do nothing else.** *Why:* a delete from the box, by mistake or by an intruder, only hides data, which stays recoverable for the 30 days.
- **The backup password is generated at setup, kept in Secrets Manager, and printed once.** *Why:* whoever can sign in to the account can always recover the backups, and the admin has a copy that does not depend on the account.
- **The deployment's settings are in Parameter Store, with the version of the repo that built it.** *Why:* restore needs only the profile and the deployment name.
- **The data volume is encrypted.**

**The box**

- **The box does not know it is on AWS.** No AWS CLI or SDK is installed, and it never calls Secrets Manager. There are two exceptions: the firewall rule below, and one root-only file, `/etc/team-box/backup.env`, holding the repository address and the backup password. *Why:* the box stays a plain Debian machine that could run elsewhere, and holds nothing that reaches further into the account. The link it fetches its files from and the link it reports ready to are plain web addresses to it.
- **Only root can reach the instance metadata address**, by a firewall rule set before any account exists. *Why:* the metadata service hands out the role's credentials and the first-boot data, which holds the backup password. No user who is not root may ever read either.
- **Credentials come from the instance role; no keys are on disk.** Static keys put in `backup.env` work in place of the role with nothing else changed, since restic reads them from its environment. Only the role is tested.
- **The box configures itself at first boot with cloud-init, with no manual steps.** *Why:* a rebuild must need nobody who knows how.
- **Packages come from Debian main only**: `btrfs-progs`, `btrbk`, `restic`, `nftables` for the firewall rule, and `pwgen` for invite passwords.
- **The data volume is btrfs, mounted outside `/home`, with a `home` subvolume mounted at `/home`.** *Why:* later additions, such as shared folders, can be sibling subvolumes.
- **It is mounted by UUID without `nofail`.** *Why:* a missing data volume must stop the boot, not start a box with empty homes on the root disk.
- **Simple quotas are turned on when the filesystem is made.** *Why:* they only count data written afterwards. A limit is set per user only when one is given.
- **Each user's home is its own subvolume.** *Why:* it can be snapshotted, limited and replaced on its own.
- **The image's default `admin` account is never created.** *Why:* its home would sit hidden under the `/home` mount. The first admin is an ordinary user, made the same way as every other.
- **A user reads their own snapshots without root and cannot read anyone else's.** Each user's snapshots are in a folder only they can open.
- **Each backup reads from the snapshot, not the live home, at a path that is the same every run.** *Why:* the backup is consistent, and a changing path would make restic re-read every file. The snapshot is shown at `/home/<user>` inside a private mount namespace.
- **Backups leave out what can be rebuilt**, and any folder holding a `.nobackup` file. **`.git` is never left out.** Common names such as `build` and `dist` are not left out, because they can hold work that cannot be rebuilt.
- **The box's files are owned by root**, whatever owner they had where they were packed. *Why:* otherwise a user whose number matches could change what root runs.
- **SSH is by key**, root cannot sign in, and admins use `sudo` without a password, because no user has one. Keys are read from `~/.ssh/authorized_keys` alone. *Why:* removing that one file is enough to remove every key a user has.
- **A password is accepted only for a user whose invite is pending, and only to enrol a key.** Every such session runs `team-box-enrol` in place of a shell, with no forwarding of any kind. The first sign-in with the enrolled key locks the password for good. An invite that is not finished in 24 hours ends, and takes any enrolled key with it, since a key never proven must not become a login. *Why:* a user who is not technical should only have to follow what the admin sends, never send anything back.
- **The accepted risk of an invite:** whoever gets both the password and the join block within the 24 hours can enrol their own key and take that account. It is accepted because the window is short, it needs two messages sent by different routes, and the real user always finds out: their password stops working, and they go to the admin, who locks the account. Inviting an admin this way needs the admin's explicit agreement, since the account then reaches everything.
- **The invite password is 16 random characters from `pwgen -s -B`**, about 90 bits. *Why:* guessing it over the network is hopeless, and users copy and paste it.
- **Invites change group membership, never sshd's settings.** *Why:* sshd reads group membership at every sign-in, while a reload makes it stop listening for a moment, cutting off whoever connects then.
- **The steps of an invite that need root go through `team-box-enrol-helper`**, which any user may run by `sudo` with no arguments. It acts only on the user who ran it, and only while their invite is pending.

**Restoring and destroying**

- **Restoring a user keeps the replaced home aside until the admin confirms.** *Why:* a restore to the wrong time can be undone.
- **Restoring a user brings back the whole home as it was, SSH keys included.** A key that stops working is fixed by inviting the user again. *Why:* keys are files in the home like any other, and how far back to go is the admin's choice.
- **Restoring the box ends every invite.** No password works on the restored box, an unproven key of a pending user is removed, and status names who must be invited again.
- **Restoring the box always restores from S3.** *Why:* it is the case that must work when everything else is gone.
- **Restoring the box recreates only people**, the accounts numbered 1000 and up, with their groups and memberships. *Why:* system accounts belong to the fresh image and may differ between image versions.
- **Destroying the machine takes a last backup first**, and stops if it fails, unless told not to.
- **Destroying everything asks the admin to type the deployment name**, and ends by showing that nothing tagged with it remains.
- **Verify removes its test users everywhere**, the backups included.

## Not built

- Removing a user, changing a quota, growing the data volume, and updating a running box to a newer version of this repo. `team-box-remove-user` exists on the box only so verify can clean up after itself.
- Limits on each user's CPU and I/O.
- Shared folders.
- Restoring by reattaching a surviving data volume, and EBS snapshots.
- Rolling a whole home back from a local snapshot.
- Keeping caches out of local snapshots.
- A bucket in a second account, or replication.
- Alerts when a backup fails. `scripts/status` has to be asked.
- Hardening beyond SSH by key, the invite rules and the security group. No second factor, and no blocking of addresses after failed sign-ins.
- Sending invites by email or any other channel; the admin relays them.
- Changing a user's admin rights.
- Any provider but AWS.

## Changing this repo

- Check scripts with `shellcheck -x` and templates with `cfn-lint`.
- Test against a real AWS account, under a deployment name of your own, and destroy everything afterwards, failed runs included. `scripts/verify` is the test of a box.
- The join block has not yet been followed end to end by a user's agent. `scripts/verify` enrols a key by password from Linux, but the block's own macOS and Linux steps are untested as written, and its Windows PowerShell commands have not been run on Windows. Test each when a machine is at hand, and say here once it has been.
- Run `tools/check-push` before every push. It takes a private file of words that must never appear, such as your test account's id; keep that file outside the repo.
