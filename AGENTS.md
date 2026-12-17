# team-box

A repo an agent follows to stand up, operate and restore a multi-user Linux box on AWS, with point-in-time backup of every home and of the folder the team shares, the machine shared between its users under a ceiling each, the programs people and their agents connect with, a database and a web server each user can turn on for themselves, with pages they can keep for the box's users, and containers each user can build and run with no root. An admin clones it, points an agent at it and answers a few questions.

Its one function is that. Other AWS setups do not belong in it, and neither does what a team does on the box: the box gives the team a folder, the programs, and a database, a web address and containers each, and what goes in them is theirs.

## Where to find the details

Helping an admin: read [docs/working.md](docs/working.md) first, then the procedure for what they want. A procedure holds the questions to raise and an order that works. The scripts are the easy path, not the only one: the decisions are yours and the admin's.

| The admin wants | Procedure |
| --- | --- |
| To prepare their computer: AWS profile, SSH key | [procedures/getting-ready.md](procedures/getting-ready.md) |
| A new box | [procedures/setup.md](procedures/setup.md) |
| An account for another person, or a new invite for one who lost their key | [procedures/add-user.md](procedures/add-user.md) |
| A user shut out at once, with everything they run stopped | [procedures/lock-user.md](procedures/lock-user.md) |
| One user's home put back to an earlier time | [procedures/restore-user.md](procedures/restore-user.md) |
| The box back after the machine was destroyed or lost | [procedures/restore-box.md](procedures/restore-box.md) |
| To know whether backups are running, or whether the box is the right size | [procedures/status.md](procedures/status.md) |
| To see or change the most memory, swap or cores one person can have | [procedures/limits.md](procedures/limits.md) |
| A bigger or smaller machine | [procedures/resize.md](procedures/resize.md) |
| Proof that backup and restore work | [procedures/verify.md](procedures/verify.md) |
| To destroy the machine, or everything | [procedures/teardown.md](procedures/teardown.md) |

Everything else, in `docs/` but for the plan of a build:

- [docs/design.md](docs/design.md): what a box is, how the machine is shared, and how homes are protected.
- [docs/layout.md](docs/layout.md): where everything is, in this repo and on the box, and how a build goes.
- [box/steps/README.md](box/steps/README.md): the plan of a build: every step in order, each a small script that sets up one thing.
- [docs/repo.md](docs/repo.md): rules for this repo, and how to change it. Read it before changing anything here.
- [docs/aws.md](docs/aws.md): rules for the AWS side.
- [docs/box.md](docs/box.md): rules for the machine, its disks, homes and backups.
- [docs/sharing.md](docs/sharing.md): how memory, swap, cores and disk are shared, and the figures.
- [docs/team.md](docs/team.md): the folder everyone shares, what a home starts with, and the programs the box installs.
- [docs/database.md](docs/database.md): the PostgreSQL cluster each user can run, and how it is backed up and restored.
- [docs/web.md](docs/web.md): the web server each user can run, the front door on ports 80 and 443, the name each user has, and the certificate.
- [docs/web-sign-in.md](docs/web-sign-in.md): how a user signs a browser in to the box's web pages, the service the front door asks, the cookies, and how a page is kept for the box's users.
- [docs/containers.md](docs/containers.md): the containers each user can build and run, with Podman under the `docker` commands, where images and volumes are kept, and what is backed up.
- [docs/access.md](docs/access.md): signing in, invites and locking a user.
- [docs/restore.md](docs/restore.md): restoring, moving to another size and destroying.
- [docs/not-built.md](docs/not-built.md): what is not built, and what was tried and dropped.
