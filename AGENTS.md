# team-box

A repo an agent follows to stand up, operate and restore a multi-user Linux box on AWS, with point-in-time backup of every home, and the machine shared between its users under a ceiling each. An admin clones it, points an agent at it and answers a few questions.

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
| To know whether backups are running, or whether the box is the right size | [procedures/status.md](procedures/status.md) |
| To see or change the most memory, swap or cores one person can have | [procedures/limits.md](procedures/limits.md) |
| A bigger or smaller machine | [procedures/resize.md](procedures/resize.md) |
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

The machine is shared. A part of its memory, and priority on its cores and disk, is kept for the system, so no user can take what the box itself needs. Everything else is one pool that all users share, admins included, with a ceiling on what any one of them can take: the most memory, swap and cores one person can have. A ceiling reserves nothing; it is there so one person's runaway program costs that person and nobody else. Swap is on a disk of its own, with a compressed cache in memory in front of it, so the memory of idle programs makes room for people who are working.

Sharing is offered because it is almost always cheaper to make one shared machine bigger than to size a machine so every user has a guaranteed part; machine sizes come in large steps, and when a box moves to the next one everyone on it gets the whole step; and many users are idle much of the time, so what they are not using is there for whoever is working.

The risk, as the admin is told it: a person who reaches their memory ceiling has their largest program ended, and nobody else's is. While that program fills its swap, other people's memory-heavy work can be slower; signing in is not. If too many people are busy at once, the box first gets slower, as idle programs move to swap and back, and if it goes on, memory runs out and the box ends the largest running program, whoever it belongs to. The answer to both is a bigger machine, and moving to one keeps everything.

Each home is protected twice:

- **Local snapshots**, hourly, kept hourly for 48 hours, daily for 14 days and weekly for 8 weeks. A user reads their own without root, to get back a file or folder.
- **Backups to S3**, hourly, with restic, kept hourly for 24 hours, daily for 14 days, weekly for 8 weeks and monthly for 12 months. The admin restores a whole home to a point in time from these. They also hold the users, groups, password hashes and SSH host keys, so a lost machine can be rebuilt exactly.

Every snapshot and backup from the last day is kept too, so one started by hand is not dropped by the next hourly run.

A user joins by invite. The admin runs add-user and sends the user two things separately: a temporary password, and a join block of instructions for the user's AI agent. The agent makes the user a key; the user sends its public half with the password; the first sign-in with the key ends the password. Until then the password gets nothing but that one step, and the invite ends by itself after 24 hours. [procedures/add-user.md](procedures/add-user.md) explains it for the admin.

## Layout

- `procedures/`: one document per procedure, followed from start to finish.
- `scripts/`: what the procedures run, on the admin's computer. Bash and the AWS CLI. `lib.sh` is shared.
- `templates/`: the two CloudFormation templates, and the join block's text. `base.yaml` is everything that outlives the machine; `machine.yaml` is the machine and its data volume; `join.md` is what add-user fills in for an invited user's agent.
- `box/`: the files that run on the box. `firstboot` and `provision` build it at first boot; `sbin/` holds the commands, `systemd/` the services and timers, `etc/excludes` what backups leave out. `limits.awk` works out how a machine divides and the recommended figures; `scripts/setup` and `scripts/resize` run the same file on the admin's computer, so the plan an admin is shown is what the box applies. `record.py` is the hourly record and the report status shows.
- `skill/team-box/`: the guide each user gets in their home, written to the Agent Skills standard.
- `tools/`: for people changing this repo, not for admins.

How a build goes: `scripts/setup` creates the base stack, uploads `box/` and `skill/` to the bucket, and creates the machine stack. The machine's cloud-init fetches those files through a link that expires within the hour and runs `box/firstboot`. Its first part installs the packages and Debian's generic kernel, prepares the data volume, and restarts the machine into that kernel; `team-box-firstboot.service` then runs the second part, and the box reports back. The stack completes only when the box says it is ready. `scripts/restore-box` creates the machine stack again in restore mode, and the second part restores the users and homes from the backups before it reports ready. `scripts/resize` updates the machine stack with a new instance type, which stops and starts the same machine.

On the box: the data volume is mounted at `/data`, with the `home` subvolume mounted at `/home`. Snapshots are in `/data/snapshots/<user>/`. Homes kept aside by a restore are in `/data/replaced/`. Pending invites are files in `/etc/team-box/invites/`, each holding its deadline; a user with a pending invite is in the group `team-box-invited`, which the fixed sshd rule in `/etc/ssh/sshd_config.d/team-box-invites.conf` (from `box/etc/sshd-invites.conf`) matches; `team-box-enrol` runs in place of a shell for an invited user, and `team-box-invites` ends invites that ran out, every five minutes and at boot. One hourly run, `team-box-backup`, takes the snapshots, backs each up from its snapshot, backs up the user records, and applies retention.

The limits: the four figures from setup are in `/etc/team-box/limits`, each a number or `recommended`. `team-box-limits` works out the rest from the machine's real size and writes it as systemd drop-ins: `user.slice.d/team-box.conf` (the pool), `user-.slice.d/team-box.conf` (each person) and `system.slice.d/team-box.conf`. `team-box-limits.service` runs it at every boot, before anyone can sign in, with the swap area and the disk model. The swap disk is found by its serial, like the data volume. `/tmp` and `/var/tmp` are bind mounts of folders in the subvolume `/data/tmp`. Every person lingers (`/var/lib/systemd/linger/<user>`). `team-box-record`, hourly on a timer of its own, appends each slice's figures to `/var/lib/team-box/record/readings`; `team-box-status` reads it.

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
- **The data volume is encrypted.** Its speed, the volume's IOPS and throughput, is set in the template, so the box can be told it.
- **Swap is on its own encrypted disk**, created and destroyed with the machine, sized from setup's swap figure. *Why:* its own disk brings its own I/O allowance, so swap traffic does not compete with the homes or the system disk; EBS charges by size only. A disk can grow but never shrink, so a move to a smaller machine keeps the disk and uses part of it.
- **The instance type is set on the instance, not in its launch template.** *Why:* a new type then stops and starts the same machine, with its disks; a new launch template would replace the machine.
- **The settings hold the instance type and the swap disk's size as they are now**, updated by every move. *Why:* a restore must build the size the box last had. The four figures in the settings are those setup was given; the figures in force live on the box and in its backups.

**The box**

- **The box does not know it is on AWS.** No AWS CLI or SDK is installed, and it never calls Secrets Manager. There are two exceptions: the firewall rule below, and one root-only file, `/etc/team-box/backup.env`, holding the repository address and the backup password. *Why:* the box stays a plain Debian machine that could run elsewhere, and holds nothing that reaches further into the account. The link it fetches its files from and the link it reports ready to are plain web addresses to it.
- **Only root can reach the instance metadata address**, by a firewall rule set before any account exists. *Why:* the metadata service hands out the role's credentials and the first-boot data, which holds the backup password. No user who is not root may ever read either.
- **Credentials come from the instance role; no keys are on disk.** Static keys put in `backup.env` work in place of the role with nothing else changed, since restic reads them from its environment. Only the role is tested.
- **The box configures itself at first boot with cloud-init, with no manual steps.** *Why:* a rebuild must need nobody who knows how.
- **Packages come from Debian main only**: `btrfs-progs`, `btrbk`, `restic`, `nftables` for the firewall rule, `pwgen` for invite passwords, and Debian's generic kernel (`linux-image-arm64` or `linux-image-amd64`).
- **The box runs Debian's generic kernel, not the cloud kernel the image boots, with zswap on (`zswap.enabled=1`).** First boot installs it, removes the cloud kernel and restarts once; a restore does the same, and a move to another size keeps it. *Why:* the cloud kernel is built without zswap, the compressed cache in front of swap. With it, an idle user who had 1.5 to 2 GB moved out came back in 8 to 9 seconds; without it, one with 0.9 GB moved out took 22 to 24. The cost is a minute more at setup and a kernel with drivers a VM does not need.
- **The data volume is btrfs, mounted outside `/home`, with a `home` subvolume mounted at `/home`.** *Why:* later additions, such as shared folders, can be sibling subvolumes.
- **It is mounted by UUID without `nofail`.** *Why:* a missing data volume must stop the boot, not start a box with empty homes on the root disk.
- **Simple quotas are turned on when the filesystem is made.** *Why:* they only count data written afterwards. A limit is set per user only when one is given.
- **Each user's home is its own subvolume.** *Why:* it can be snapshotted, limited and replaced on its own.
- **The image's default `admin` account is never created.** *Why:* its home would sit hidden under the `/home` mount. The first admin is an ordinary user, made the same way as every other.
- **A user reads their own snapshots without root and cannot read anyone else's.** Each user's snapshots are in a folder only they can open.
- **Each backup reads from the snapshot, not the live home, at a path that is the same every run.** *Why:* the backup is consistent, and a changing path would make restic re-read every file. The snapshot is shown at `/home/<user>` inside a private mount namespace.
- **Backups leave out what can be rebuilt**, and any folder holding a `.nobackup` file. **`.git` is never left out.** Common names such as `build` and `dist` are not left out, because they can hold work that cannot be rebuilt.
- **The box's files are owned by root**, whatever owner they had where they were packed. *Why:* otherwise a user whose number matches could change what root runs.
- **The system's part is 2 GB, plus 1 GB more at 32, 64, 128 and 256 GB of machine memory, and priority on the cores and the disk.** It is never asked of the admin. Users together can never reach it. *Why:* measured, the system needs about 900 MB without swap: the kernel's own bookkeeping, which grows with the machine, and the backup run, which grows with the data backed up. The steps are a guess at that growth, to be tuned from production.
- **The pool is systemd's own `user.slice`, with everything but the system's part as its ceiling.** The machine's memory is what the kernel reports, a few percent below the type's size: an 8 GB machine gives a pool of 5.6 GB. Admins are in the pool like everyone else. *Why:* one model is easy to explain; with the pool full, a test admin still signed in and used `sudo` every time, though their own memory work ran about 7 times slower while it lasted.
- **Each person's ceilings are set once, for everyone, in `user-.slice.d`: `MemoryMax`, `MemorySwapMax` and `CPUQuota`.** They apply to a user added later and to admins. A person at their memory ceiling, and their swap ceiling, has their largest program ended by the kernel, and nobody else is touched; below it they draw on the pool freely. A person at their cores ceiling is slowed, nothing is ended, and they cannot use cores that are idle. *Why:* a guaranteed minimum inside a shared pool was tested and does not hold: when the pool ran out, the kernel ended the largest program whatever was protected. Only ceilings are offered.
- **The figures are a list, not a rule**, read from the machine's memory for memory and from its cores for cores, so a memory-heavy type gets both: the most memory per person is the whole pool under 8 GB, then 3, 6, 12, 18, 24 and 32 GB at 8, 16, 32, 64, 128 and 256 GB; the most cores 1, 2 and 3 at 2, 4 and 8 cores, then 6 at 16 and 6 more each time the cores double; the swap area half the machine's memory; the most swap per person 2 GB. A machine between two listed sizes takes the smaller one's figure. *Why:* the owner's best guesses, from no source and no test, kept where an admin can follow them. Production, read through status, is what tunes them.
- **The ranges an admin may choose from:** swap from 1 GB to twice the machine's memory, in whole GB; the most swap per person from 1 GB to the whole swap area; the most memory per person from 1 GB to the whole pool; the most cores per person from 0.25 to all the machine's cores. A figure outside its range is refused, with the range named. A box always has swap: the design counts on idle programs moving to it.
- **A figure left at its recommendation follows the machine; a figure the admin set stays as set.** They are kept in one file on the box, `/etc/team-box/limits`, and worked out again from the machine's real size at every boot. A change on a running box takes effect at once, without a restart, except the swap area's size, which changes with a move. The file is in the system backup, so a restore brings it back.
- **Cores are shared by weights:** each user the same, and the system twice all users together. With every core busy the system gets two-thirds and users a third; an unchanged hourly backup, about 24 s of CPU, still finishes in under a minute.
- **Disk speed is shared by weights**, each user the same and the system twice all users together, with no maximum per user. Weights need the kernel's `io.cost`, told the data volume's real IOPS and throughput and held to them (`max=100`). *Why:* its own model took a gp3 volume for four times as fast as it is and never saw it busy; a sequential writer kept 97% of the disk. With the real model, two users got about equal parts by cost, and one alone got 84% of the disk. The model is written at every boot from the figures the template gives; the QoS values were a starting point, not tuned. btrfs charges disk work, writes through the page cache included, to the user who did it.
- **Every user lingers**: their slice lasts from boot to shutdown, signed in or not. add-user turns it on, and a restore turns it on again for every person, since the setting lives outside the home. *Why:* memory a user leaves behind, such as a file in `/dev/shm`, stays charged to them and under their own ceiling, where without lingering it was charged to the pool with nobody to end; the kernel's figures for each user last for the recorder; and a user's own systemd timers, the only way to schedule work since cron is not installed, run inside their slice under their ceilings while they are away. A user may turn it off for themselves; then systemd removes their `/dev/shm` files at their last sign-out.
- **`/tmp` and `/var/tmp` are on the data volume**, two bind mounts of folders in one subvolume, `/data/tmp`, whose quota is a tenth of the volume. They are mounted from the first moment after boot, before anyone signs in. They are never snapshotted or backed up; files there survive a restart, and the system's usual cleaning by age is kept. *Why:* Debian holds `/tmp` in memory, where a file counts against its writer's memory and outlives their programs, and `/var/tmp` on the root disk; they were the only places an ordinary user could write on the root disk, so now there is none. One user can fill the subvolume for everyone, as on any shared machine, but never the homes or the root disk. `/dev/shm` and each user's runtime folder stay in memory, as programs such as PostgreSQL expect, and count against the user's own memory ceiling; they get no cap of their own.
- **zswap is charged to the user whose pages it holds**, so to the pool and never to the system's part. A page in it counts twice for its user: its compressed size against their memory ceiling and its full size against their swap ceiling. Its pool is the kernel's default, at most 20% of RAM for the whole box, compressed with lzo. No swap in memory (zram): its memory is charged to nobody, so it would let users pass the pool's ceiling in real RAM.
- **`systemd-oomd` is not used**, and Debian's image does not install it. *Why:* it never ends one program; it ends a whole group, which for an SSH user is the whole login. Each person's memory and swap ceilings already bound how long one runaway can slow the box.
- **A backup started by hand runs in the system's part**, as the hourly one does: `team-box-backup` started from a session runs itself again under `systemd-run` in `system.slice`. *Why:* from an admin's session it would run in that admin's slice, under their own memory and cores ceilings, without the system's priority.
- **Removing a user turns their lingering off first.** *Why:* a linger file left behind keeps the user number's manager running, and a new user given that number later has it stopped under them, their `/dev/shm` files with it.
- **Status records once an hour**, on a timer of its own, so a failed backup does not stop it: each person's peak memory and swap (the kernel's own peak figures, so a burst between readings is kept), programs ended for memory, and time held back at their cores ceiling, with the pool's and the system's. The record keeps 30 days, lies on the root disk, and is not backed up. *Why:* the kernel keeps these only while a slice exists, and a restart clears them; what happened between the last reading and a restart is lost, which is accepted.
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
- **Restoring the box recreates only people**, the accounts numbered 1000 and up, with their groups and memberships. It brings back the limits as they were at the last backup, on a machine of the size the box last had, and every person lingers again. *Why:* system accounts belong to the fresh image and may differ between image versions.
- **Moving to another size keeps everything but what is in memory.** The machine stops and starts; the address, the disks, the users and the backups stay. The new type must be of the same kind, ARM or Intel, since the disk holds one kind's system.
- **Destroying the machine takes a last backup first**, and stops if it fails, unless told not to.
- **Destroying everything asks the admin to type the deployment name**, and ends by showing that nothing tagged with it remains.
- **Verify removes its test users everywhere**, the backups included.

## Not built

- Removing a user, changing a quota, growing the data volume, and updating a running box to a newer version of this repo. A box built before moving was possible cannot be moved; it is rebuilt with a restore. `team-box-remove-user` exists on the box only so verify can clean up after itself.
- Dedicated memory per user, and any minimum or protected amount for a user. Tested and dropped: a protected amount did not change who the kernel ended when the pool ran out.
- Anything that chooses which program is ended when the pool runs out. The kernel's choice, the largest, is accepted and told to the admin. A watcher of our own and `systemd-oomd` were both left out.
- A machine worked out from a head count, and an overcommit figure.
- A maximum on disk speed per user, and any question about disk speed. Equal weights share the disk without holding back someone alone on it. If the disk model were dropped, the fallback is no disk weights at all.
- A limit on processes per user; the system's own default stands.
- Cron and containers for users. Neither is installed or tested under a user's ceilings; containers a user starts may not be counted in the pool.
- A cap on `/dev/shm`. Each user's memory ceiling already limits it.
- Alerts when a program is ended. `scripts/status` has to be asked.
- A procedure that changes the data volume's speed. If one is added, it must give the box the new IOPS and throughput, which the disk model is written from.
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
- Moving between ARM and Intel.

## Changing this repo

- Check scripts with `shellcheck -x` and templates with `cfn-lint`.
- Test against a real AWS account, under a deployment name of your own, and destroy everything afterwards, failed runs included. `scripts/verify` is the test of a box.
- The join block has not yet been followed end to end by a user's agent. `scripts/verify` enrols a key by password from Linux, but the block's own macOS and Linux steps are untested as written, and its Windows PowerShell commands have not been run on Windows. Test each when a machine is at hand, and say here once it has been.
- Run `tools/check-push` before every push. It takes a private file of words that must never appear, such as your test account's id; keep that file outside the repo.
