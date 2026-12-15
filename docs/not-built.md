# Not built

What this repo does not do, including what was tried and dropped.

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
