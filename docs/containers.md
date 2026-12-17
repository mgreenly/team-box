# Containers

Rules for the containers each person can build and run, with their reasons.

## What it is

- **Containers are run by rootless Podman, from Debian. There is no Docker daemon and no `docker` group.** *Why Podman and not Docker:* Docker's ordinary setup is a system daemon and a `docker` group, and every member of that group is root on the box. Closed homes, each person's maximums and locking a user would all stop holding. Podman has no daemon: a container is its owner's own process.
- **The commands a Docker user knows are provided, and the documents say plainly that Podman is underneath.** `docker` is Debian's `podman-docker`, which runs Podman. `docker compose` is the real Docker Compose, version 2, Debian's `docker-compose`, talking to the person's own Podman over its socket. *Why:* people and their agents reach for Docker by habit, and a compose file should run as written.
- **Neither command says on each run that it is Podman.** The file `/etc/containers/nodocker` silences `docker`, and `compose_warning_logs = false` silences `docker compose`. *Why:* a notice on every run is noise in every script and log. The skill and these documents say it instead.
- **Nine packages are installed by name, with nothing recommended:** `podman`, `podman-docker`, `docker-compose`, `uidmap`, `passt`, `catatonit`, `aardvark-dns`, `containers-storage` and `dbus-user-session`. They bring nine more that they depend on, about 220 MB in all. *Why by name:* Podman recommends a second builder, a checkpoint tool and an older network helper, and Debian also carries a Docker client and daemon; none of them is wanted, and a daemon must never arrive unasked. The step fails the build if a `docker` group exists afterwards.
- **It is on for everyone, with no command of the box's own and no enable step.** This departs from the database and the web server. *Why:* there is nothing to turn on. Setup asks no question about it, and every box has it.
- **Nothing of Podman's runs for a person until they use it.** Their own systemd listens on their Podman socket, `/run/user/<number>/podman/podman.sock`, from one unit turned on for everyone, and starts Podman's service when something connects; the service stops again when idle. `docker` itself runs Podman directly and leaves nothing behind.
- **`docker compose` finds the person's socket by `DOCKER_HOST`**, set at every SSH sign-in by a line the box adds to sshd's PAM file, and for the services and timers a person runs, in `/etc/environment.d`. These are the two places `PGHOST` is set, for the reason [database.md](database.md) gives.
- **A short image name means Docker Hub**, with no question asked: `unqualified-search-registries = ["docker.io"]`. *Why:* as Debian ships it, a short name that is not on its list fails, and Docker users write short names.
- **A build uses Podman's builder.** A Dockerfile feature that needs BuildKit may fail. Swarm and a compose file's `deploy:` settings are not supported. A port below 1024 cannot be published. These are left as they are, and the skill says so.

## Memory and cores

- **A person's containers, and everything in them, are in that person's slice**, under their memory, swap and cores maximums and in the pool ([sharing.md](sharing.md)). A container that passes its owner's memory maximum has its largest program ended by the kernel, and nobody else is touched. No limit is set on one container beyond what its owner gives it.
- **A person's sub-user-ids are the range `useradd` gives them**, 65,536 numbers each, in `/etc/subuid` and `/etc/subgid`. Removing a user gives the range up. Both files are in the hourly system backup and a restore of the box puts them back line for line, so files in volumes keep their owners. Nothing was added for this; verify proves it.
- **Memory a container puts in a memory-backed folder belongs to no program**, so ending programs does not free it, and the kernel can end the person's own systemd with everything they run. Nobody else is touched. A person can do the same with `/dev/shm` and no container. Their systemd starts again at their next sign-in, or when an admin runs `systemctl start user@<number>`.
- **Three notes Podman keeps of what is running are removed each time a person's systemd starts**: the file that says it has looked since boot, the number of its helper program, and its locks in `/dev/shm`. *Why:* after their systemd was killed the notes are stale, and Podman refuses every command until they are gone. Nothing of the person's runs when their systemd starts, so nothing is lost, and Podman looks again at what is really there.

## Where things are kept

- **Each person has a place of their own for containers, `/data/containers/<username>`**: a subvolume only they can enter, outside the home, in no snapshot and no backup. add-user makes it; a restore of the box makes it again, empty; removing a user deletes it.
- **Images, each container's own files and Podman's database are in that place**, in `storage`. *Why outside the backup:* images are large and can be pulled or built again, and the database only says what exists there.
- **The files of a pull or a build go there too**, in `storage/tmp` (`image_copy_tmp_dir = "storage"`). `/tmp` and `/var/tmp` are shared by everyone and are not used for them: a pull of three common images put 395 MB in the place and nothing in `/tmp`.
- **A folder `scratch` in the place is for data that need not be kept.** A person mounts it, or a folder in it, into a container for a cache or a test database.
- **Named volumes and Podman's secrets are in the home**, in `~/.local/share/containers/volumes` and `~/.local/share/containers/secrets`, and so in the hourly snapshots, the backups and a restore. They are data.
- **They are reached from the place by two links**, `storage/volumes` and `storage/secrets`. *Why links:* Podman's settings file does not expand `$HOME` or `$USER`, so one file for everyone cannot name a folder per person. A settings file in each home, or one named by a variable, both work until the setting goes missing in some context; Podman then refuses every command, because the folder it is given is not the one in its database. A link has no such moment.
- **The links are put in order each time the place is made and each time the person's systemd starts**, by `box/containers/place.sh`, run as the person. A link that is gone, leads elsewhere, or has an empty folder in its place is made again, and the folders in the home are made if the home lacks them. So a restored home, a rebuilt box and a place a person emptied all end with volumes in the home. A folder with something in it standing where a link belongs is left alone, since moving data is its owner's to do; status names that person.
- **Registry sign-ins are kept in `~/.docker/config.json`**, for Podman and Compose alike, by `REGISTRY_AUTH_FILE`, set the way `DOCKER_HOST` is. *Why:* Podman otherwise keeps them in the runtime folder, which a restart empties. Podman reads Docker's file with nothing set; the variable is what makes it write there.
- **A container is defined by a file in the home**: a compose file, or a unit file. *Why:* the database is outside the backup, so after a restore nothing else remembers a container. The skill teaches no other way.

## Disk

- **A person's quota is one limit over their home and their place together.** It is set on a quota group numbered by their user number, `1/<number>`, that both subvolumes are members of. A person with no quota has no limit in either. *Why one limit:* an image store with a limit of its own would be a second figure to choose for every user.
- **A home made again by a restore joins the group again, and the home it replaced leaves it**, so what is kept aside until the admin confirms does not count against its owner. Snapshots are not in the group, as they were not under the limit before.
- **At the quota a pull, a build and a new container are refused**, with "disk quota exceeded". Removing images frees the space at once, since no snapshot holds them.
- **The file a person reads their use from says how much of it is images and containers.**

## What it costs the backup

Measured on a box with five users and a 12 GB data volume:

- nginx, postgres:17 and python:3 together take 1.73 GiB in a person's place, in 48,000 files. None of it is snapshotted or backed up.
- The hourly run took 7.2 to 7.7 seconds with no volume; 11.3 the first time a 300 MB volume with 2,000 small files was there; 7.4 with it unchanged; 14.1 after the 300 MB file was rewritten whole; 10.9 after 10 MB of it changed.

The rule these lead to:

- **A file in a volume that changes is read again whole by every hourly backup, and kept by every snapshot until it ages out. Throwaway data goes in the scratch folder, not in a volume.** A volume that does not change costs nothing. The skill says which to use when.
- **A database in a volume is backed up as a file**: it comes back as after a power cut. The box's own PostgreSQL ([database.md](database.md)) is the first choice for a database.

## Network

- **No container is reachable from the internet except through the front door and its owner's nginx.** The security group lets in SSH and, where the box serves pages, 80 and 443, and nothing else.
- **A port a person publishes is open to every person on the box**, as any local port is. The skill says so.
- **A container that serves the web is reached by its owner's nginx over a Unix socket in the runtime folder, never a published port**, for the reason [web.md](web.md) gives for programs. The socket is in a folder of the runtime folder that is mounted into the container. When the image's program does not run as root, the container is run with the person mapped to that program's user, so the socket is the person's and their nginx can open it.
- **Such a container receives the header that names a signed-in visitor**, as any program behind the person's nginx does ([web-sign-in.md](web-sign-in.md)), and the visitor's address in `X-Forwarded-For`.
- **The team folder is closed inside a container unless it is started with `--group-add keep-groups`.** A container starts without its owner's other groups, and the folder is open to a group.

## Always on

- **A container that should always run is a Podman unit file in `~/.config/containers/systemd/`.** The person's systemd runs it: it starts at boot, stays up after sign-out and is started again after it ends, because every person lingers. An image built from the person's own Dockerfile gets a build file beside it, so it is built again when it is gone.
- **A compose project that should always run is a unit of the person's own that runs `docker compose up`, and `docker compose stop` when it stops.** *Why stop and not down:* the containers are kept and used again, so an image that declares a volume of its own does not leave a new one in the home at every start. *Why not a restart setting:* that is kept in Podman's database, and nothing reads the database when the box starts. A unit is also the only form that comes back after a rebuild of the box, when the database is empty.

## Lock, restore, status

- **Locking a user stops their containers at once and keeps them stopped**, under the one rule for the box ([access.md](access.md)): their systemd is stopped and does not start at boot. Nothing was built for it. A new invite brings back what ran from a unit.
- **Restoring a home stops the person's services, their containers among them, before the home is swapped and starts them after.** Volumes then hold what they held at that time. Podman's database is not restored with the home; it is kept, and told to forget each volume the home in place does not hold, so the next use of that name makes it new. A volume whose folder is there is never touched, and one that was forgotten and whose folder comes back is taken up again with its data. The same holds for `--undo`. Podman is asked once the person's systemd is up, from a unit of its own: asked earlier it waits for that systemd for ever. So a unit that uses a volume made after the chosen time can fail once, and is started again. *Why not clear every container:* it was tried without, and containers came back with the right data; only a volume made after the chosen time has no folder, and Podman fails on that until it forgets it.
- **A restore of the box brings each place back empty, with its links.** A container or project run from a unit pulls or builds its image and starts with its volumes' data, with no step by anyone. One started only by hand is not running until its owner starts it from its file.
- **Status says, for each person who uses containers, what their place holds and how many containers they have running**, counted from the kernel's groups, so no command of Podman's is run as them. It names a person whose links do not lead into their home.

Not built: see [not-built.md](not-built.md).
