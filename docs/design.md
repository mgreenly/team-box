# What a box is

What gets built, how the machine is shared between its users, and how each home is protected.

One Debian 13 machine in its own small network, with a fixed address, reached by SSH and, on a box that serves web pages, on ports 80 and 443. Every user's home is its own btrfs subvolume on a separate encrypted data volume, and so is `/srv/team`, the one folder every user shares. The box installs the programs people and their agents connect with, and keeps them up to date. [team.md](team.md) has both.

Each user can turn on a PostgreSQL cluster of their own, with no admin. It is a folder in their home, run by their own systemd and reached by them alone, so it is protected with the home and counted against their quota and ceilings. Nobody has one until they ask. [database.md](database.md) has the rules.

Each user can build and run containers, with the `docker` and `docker compose` commands a Docker user knows. Underneath is rootless Podman: no daemon, no group that gives root, and a container is its owner's own process, under their ceilings and stopped when they are locked. Images are kept outside the home and are in no backup; named volumes are in the home and are protected with it. One quota covers both. [containers.md](containers.md) has the rules.

Each user can also turn on a web server of their own, with no admin: an nginx run by their own systemd, with its configuration and pages in their home. The box's one front door, the only thing listening on ports 80 and 443, forwards `https://<username>.<box-name>/` to it, under one certificate for the box's name and every name under it. A name each, and not a path each, is what makes a browser keep one user's pages apart from another's. Whether a box serves pages at all is chosen at setup. [web.md](web.md) has the rules.

On such a box a user can keep pages for the box's users only. A user signs a browser in by approving a code from their SSH session, or by opening a link their SSH session gives them; there is no password and no outside service. The front door asks a small sign-in service about each request and tells each user's site who the visitor is, and the site decides. `~/www/private` is kept that way from the start, and everything else is public. [web-sign-in.md](web-sign-in.md) has the rules.

Debian's security updates are applied every day. The box never restarts by itself, so when an update needs a restart, everyone is told at sign-in until an admin restarts it. [box.md](box.md) has the rule.

The machine is shared. Some of its memory is reserved for the system, and the system has priority on the cores and disk, so no user can take what the box itself needs. Everything else is one pool that all users share, admins included, with a ceiling on what any one of them can take: the most memory, swap and cores one person can have. A ceiling reserves nothing; it is there so one person's runaway program costs that person and nobody else. Swap is on a disk of its own, with a compressed cache in memory in front of it, so the memory of idle programs makes room for people who are working.

Sharing is offered because it is almost always cheaper to make one shared machine bigger than to size a machine so every user has a guaranteed part; machine sizes come in large steps, and when a box moves to the next one everyone on it gets the whole step; and many users are idle much of the time, so what they are not using is there for whoever is working.

The risk, as the admin is told it: a person who reaches their memory ceiling has their largest program ended, and nobody else's is. While that program fills its swap, other people's memory-heavy work can be slower; signing in is not. If too many people are busy at once, the box first gets slower, as idle programs move to swap and back, and if it goes on, memory runs out and the box ends the largest running program, whoever it belongs to. The answer to both is a bigger machine, and moving to one keeps everything.

Each home, and the team folder, is protected twice:

- **Local snapshots**, hourly, kept hourly for 48 hours, daily for 14 days and weekly for 8 weeks. A user reads their own without root, to get back a file or folder, and any user reads the team folder's.
- **Backups to S3**, hourly, with restic, kept hourly for 24 hours, daily for 14 days, weekly for 8 weeks and monthly for 12 months. The admin restores a whole home to a point in time from these, and a rebuilt box gets the team folder back from them. They also hold the users, groups, password hashes and SSH host keys, who is locked, and the web certificate with its key, so a lost machine can be rebuilt exactly.

Every snapshot and backup from the last day is kept too, so one started by hand is not dropped by the next hourly run.

A user joins by invite. The admin runs add-user and sends the user two things separately: a temporary password, and a join block of instructions for the user's AI agent. The agent makes the user a key; the user sends its public half with the password; the first sign-in with the key ends the password. Until then the password gets nothing but that one step, and the invite ends by itself after 24 hours. [procedures/add-user.md](../procedures/add-user.md) explains it for the admin.

A user is shut out by locking them: no password, no key, no session, no signed-in browser, and everything they run stopped for good, their database, their web pages and their containers included. A new invite lets them back in, with their services as they were. [access.md](access.md) has the rule.
