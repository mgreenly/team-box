# Not built

What this repo does not do, including what was tried and dropped.

- Removing a user, changing a quota, growing the data volume, and updating a running box to a newer version of this repo. A box built before moving was possible cannot be moved; it is rebuilt with a restore. `team-box-remove-user` exists on the box only so verify can clean up after itself.
- Dedicated memory per user, and any minimum or protected amount for a user. Tested and dropped: a protected amount did not change who the kernel ended when the pool ran out.
- Anything that chooses which program is ended when the pool runs out. The kernel's choice, the largest, is accepted and told to the admin. A watcher of our own and `systemd-oomd` were both left out.
- A machine worked out from a head count, and an overcommit figure.
- A maximum on disk speed per user, and any question about disk speed. Equal weights share the disk without holding back someone alone on it. If the disk model were dropped, the fallback is no disk weights at all.
- A limit on processes per user; the system's own default stands.
- A PostgreSQL cluster shared between users, or any way for one user to reach another's databases; access to a cluster from outside the box other than through its owner's SSH session; more than one cluster for a user, a choice of PostgreSQL version, and extensions beyond what Debian's package installs.
- Continuous archiving of a cluster's write-ahead log: a database goes back to an hourly snapshot or backup, never to a moment between two.
- Moving a cluster to a new PostgreSQL major version. It becomes necessary when the box moves to a new Debian release, which is itself not built.
- Restarting a user's cluster after Debian updates PostgreSQL. It runs the earlier programs until its owner restarts it or the box restarts.
- Limits on one cluster's memory or cores. It runs in its owner's slice, under their ceilings, `/dev/shm` included.
- Getting one database out of a backup in S3 without restoring the whole home. `team-box-db` reads local snapshots only.
- Cron and containers for users. Neither is installed or tested under a user's ceilings; containers a user starts may not be counted in the pool.
- A cap on `/dev/shm`. Each user's memory ceiling already limits it.
- Alerts when a program is ended. `scripts/status` has to be asked.
- A procedure that changes the data volume's speed. If one is added, it must give the box the new IOPS and throughput, which the disk model is written from.
- More than one shared folder, a team some users are not on, and a quota on the team folder.
- Putting the team folder back to an earlier time on a running box. Files are copied back from its snapshots; only a restore of the whole box restores it from S3.
- Updating the team folder or a home from this repo after it was started. Both are written once.
- Removing a program, pinning one to a version, and adding one without changing this repo.
- The team's programs on the `PATH` of a command run over SSH without a login shell.
- Restoring by reattaching a surviving data volume, and EBS snapshots.
- Rolling a whole home back from a local snapshot.
- Keeping caches out of local snapshots.
- A bucket in a second account, or replication.
- Alerts when a backup fails. `scripts/status` has to be asked.
- Restarting the box by itself after a kernel update, and restarting the programs that still hold a library an update replaced. Sign-in and `scripts/status` say a restart is waiting ([box.md](box.md)).
- Hardening beyond SSH by key, the invite rules, the security group, and the order of the `PATH`, which keeps a program in the team folder from taking the place of a system command ([team.md](team.md)). No second factor, and no blocking of addresses beyond what Debian's sshd does by itself ([access.md](access.md)).
- Sending invites by email or any other channel; the admin relays them.
- Changing a user's admin rights.
- Any provider but AWS.
- Moving between ARM and Intel.
