# How a box is built

The plan of a build. Each step is a script in this folder that sets up one thing, and the build runs them in the order listed here. The scripts hold the exact commands and settings; the rules they carry out, with their reasons, are in [docs/](../../docs/).

This file is what the build reads. `box/provision` takes the steps from the numbered lines under the two headings below, in order, and runs nothing else.

- To reorder the build, reorder the lines.
- To add a step, put a script in this folder and add a line for it.
- To leave a step out, remove its line and its script.

A line is a number, then a link whose text and target are both the script's name, then anything. Before it runs a single step, the build stops if a line is not written that way, if a line names a script that is not here, or if a script here is on no line or on two.

A step runs as root with `bash`, and a step that fails stops the build. The values setup gave the build are in `/etc/team-box/provision.env` until the build ends; a step that needs them reads that file.

## Before the restart

1. [root-disk](root-disk): checks the root disk is the size the template asked for.
2. [packages](packages): installs what the box runs on, from Debian. Rule: [box.md](../../docs/box.md).
3. [updates](updates): has Debian's security updates applied daily, and never a restart. Rule: [box.md](../../docs/box.md).
4. [metadata-firewall](metadata-firewall): lets only root reach the instance metadata address. Rule: [box.md](../../docs/box.md).
5. [data-volume](data-volume): makes the data volume btrfs with quotas, mounted at `/data`, with the homes at `/home`. Rule: [box.md](../../docs/box.md).
6. [team-volume](team-volume): makes the team folder's subvolume, mounted at `/srv/team`. Rule: [team.md](../../docs/team.md).
7. [tmp](tmp): puts `/tmp` and `/var/tmp` on the data volume. Rule: [sharing.md](../../docs/sharing.md).
8. [settings](settings): writes what the box keeps of how it was set up, and the four figures for swap, memory and cores.
9. [commands](commands): puts the box's commands, services, timers and sign-in file in place.
10. [postgres](postgres): installs PostgreSQL with no cluster of the system's, and the command and service each person runs a cluster of their own with. Rule: [database.md](../../docs/database.md).
11. [web](web): installs nginx, certbot and qrencode with nothing running, and the command and service each person runs a web server of their own with. On a box that serves no web pages, the command alone. Rule: [web.md](../../docs/web.md).
12. [containers](containers): installs Podman, the `docker` command that runs it and Docker Compose, with nothing running and no `docker` group, and sets where each person's images are kept. Rule: [containers.md](../../docs/containers.md).
13. [limits](limits): has the limits, the swap area and the disk model set at every boot. Rule: [sharing.md](../../docs/sharing.md).
14. [kernel](kernel): makes Debian's generic kernel the only one, with the compressed swap cache on. Rule: [sharing.md](../../docs/sharing.md).

The box restarts here, into that kernel.

## After the restart

1. [kernel-check](kernel-check): checks the restart booted the generic kernel.
2. [backup-secret](backup-secret): writes the root-only file with the backup repository's address and password. Rule: [box.md](../../docs/box.md).
3. [sign-in](sign-in): sets SSH to keys only, no root, and the rule for invites. Rule: [access.md](../../docs/access.md).
4. [sudo](sudo): gives admins `sudo` without a password, and every user the enrol helper. Rule: [access.md](../../docs/access.md).
5. [backup-repository](backup-repository): makes the backup repository in the bucket. A fresh build only.
6. [team-folder](team-folder): makes the team's account, the folder's permissions and its starting files. A fresh build only. Rule: [team.md](../../docs/team.md).
7. [restore](restore): brings the users, their homes, the team folder and the certificate back from the backup, and starts each person's own services but a locked user's. A restore only. Rule: [restore.md](../../docs/restore.md).
8. [admin](admin): makes the first admin.
9. [web-sign-in](web-sign-in): makes the sign-in service's account and turns on the two sockets it is reached on, then asks it once on each, so a service that cannot answer fails the build. Only on a box that serves web pages. Rule: [web-sign-in.md](../../docs/web-sign-in.md).
10. [web-front](web-front): gets the certificate unless the restore brought one back, and starts the front door on ports 80 and 443. Only on a box that serves web pages. Rule: [web.md](../../docs/web.md).
11. [services](services): turns on the hourly backups and record, the invite and usage timers and the daily program updates, and restarts sshd.
12. [programs](programs): installs the programs that do not come from Debian. Rule: [team.md](../../docs/team.md).
13. [first-backup](first-backup): takes the first snapshot and backup of everything.
14. [ready-check](ready-check): looks at the whole box once more before it reports ready.
