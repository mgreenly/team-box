---
name: team-box-containers
description: Build and run containers on this shared computer, with the docker and docker compose commands. Use when the user wants to run a ready-made service from an image, build an image from a Dockerfile, run a compose file, try code in a clean system, keep a container running after a restart, put a container on the web behind their own address, sign in to Docker Hub or another registry, or asks where images and volumes are kept, why a container was ended, why disk is full, or why a container is gone after a restart. Also whenever you are about to type docker, docker-compose, podman or sudo docker here: this computer runs containers with Podman, with no daemon and no root, and a few things are done one way only.
---

# Containers on this computer

Every person on this computer can build and run containers, with no admin and nothing to turn on. The commands are the ones a Docker user knows:

```sh
docker run --rm alpine echo hello
docker build -t myapp .
docker compose up -d
```

**Underneath it is Podman, not Docker.** There is no Docker daemon. `docker` here is a small command that runs Podman, and `docker compose` is the real Docker Compose, talking to the user's own Podman. A container is the user's own process: it belongs to them, counts in their memory and cores, and no other user can see it.

Everything below runs as the user. **Never `sudo docker`, and there is no `docker` group**: neither exists here and nothing needs them. *Why:* a Docker daemon would make everyone in its group root on a computer that many people share. If a step seems to need root, stop and see the last section.

Nothing of Podman's runs for a user until they start a container.

## What differs from Docker

| Docker habit | Here |
| --- | --- |
| `sudo docker ...`, or joining the `docker` group | plain `docker ...`; neither exists |
| A port below 1024, such as `-p 80:80` | refused. Use a port from 1024 up; for the web, use no port at all: see "A container on the web" |
| `--restart always` to survive a reboot | not enough here: see "A container that is always on" |
| A Dockerfile feature that needs BuildKit, such as `RUN --mount=type=cache` | may fail. Builds use Podman's builder. Plain Dockerfiles build as written |
| Swarm, `docker stack`, `deploy:` settings in a compose file | not supported |
| Files a container writes in a mounted folder are root's | they are the user's own. Root inside a container is the user outside, and nothing more |
| `docker system prune` to get disk back | works, and is the first thing to try when the disk is full |

A short image name means Docker Hub, as with Docker: `nginx` is `docker.io/library/nginx`.

## Where things are kept, and which to use

| What | Where | Backed up |
| --- | --- | --- |
| Images, and each container's own files | `/data/containers/<username>/storage` | **no** |
| Named volumes | `~/.local/share/containers/volumes` | yes, every hour, with the home |
| Secrets made with `podman secret` | `~/.local/share/containers/secrets` | yes |
| Registry sign-ins | `~/.docker/config.json` | yes |
| A scratch folder, for anything that need not be kept | `/data/containers/<username>/scratch` | **no** |
| Compose files, Dockerfiles, unit files | wherever the user keeps them in the home | yes |

Get the username with `id -un`.

The rules that follow from it:

- **Data goes in a named volume.** `-v shopdata:/data`, or `volumes:` in a compose file. It is in the home, so it is in the hourly snapshots and the backup, and comes back when the home is restored.
- **Anything a container writes outside a volume is lost** when the container is removed, and is in no backup.
- **Throwaway data goes in the scratch folder**, not a volume: caches, downloads, build output, a test database. Mount it as a folder: `-v /data/containers/alex/scratch/cache:/cache`, after `mkdir -p` of that folder. *Why:* a file in a volume that changes is read again whole by every hourly backup and kept in every snapshot. A cache in a volume costs the backup and the user's disk for nothing.
- **Images are not backed up**, since they can be pulled or built again. After the computer is rebuilt they are gone and are fetched again.
- **A container is defined by a file in the home**: a compose file, or a unit file. Never only by a `docker run` typed once. *Why:* Podman's own list of containers is outside the backup. After a restore nothing but the files remembers what was running.

A database in a volume is backed up like any other file: it comes back as it would after a power cut, which PostgreSQL and most databases recover from. For PostgreSQL the first choice is the user's own cluster on this computer, with the `team-box` skill's "My own database", which is backed up in a cleaner state.

Files inside a volume belong to the container's own users, so the user may not be able to open them directly. Read them through a container: `docker run --rm -v shopdata:/data alpine ls -la /data`.

## Disk, memory and cores

- Everything a user's containers take counts as theirs. A container that passes the user's memory maximum is ended by the computer, like any program. `docker inspect NAME --format '{{.State.OOMKilled}}'` says `true` then.
- Images and containers count against the user's disk quota together with the home, where they have one. See it with `cat /var/lib/team-box/usage/$USER`. When a pull says "disk quota exceeded", free space with:

```sh
docker system df           # what takes the space
docker image prune -a      # remove images no container uses
docker system prune        # remove stopped containers and unused networks too
```

- Docker Hub counts pulls made without a sign-in for this whole computer as one address, so a user can be refused because of someone else's pulls. Signing in with a free account gives them their own allowance: see "Sign in to a registry".

## Run a compose project

Keep each project in a folder of its own in the home, such as `~/projects/board`, with its `compose.yaml` and any Dockerfile. Run it from there:

```sh
cd ~/projects/board
docker compose up -d        # build what needs building, and start everything
docker compose ps           # what is running
docker compose logs -f      # what it prints
docker compose down         # stop and remove the containers; volumes are kept
```

A compose file is used as written: several services, `build:`, named volumes, networks, published ports. Services reach each other by their names.

To try a service that publishes no port, ask from inside it: `docker compose exec web wget -qO- http://localhost:8000/`, with whatever the image has for fetching.

Some images declare a volume of their own, such as `redis` and `postgres` for `/data` and `/var/lib/postgresql/data`. When the compose file gives that path nothing, each new container gets a new volume with no name, in the home and in every backup. Give the path a named volume when the data matters and a scratch folder when it does not. `docker volume ls` shows them, and `docker volume prune` removes those no container uses.

Started this way, the project runs until the computer restarts. **`restart: always` in the file does not bring it back after a restart.** To have it start with the computer, see the next section.

## A compose project that is always on

Write `~/.config/systemd/user/board.service`:

```ini
[Unit]
Description=board, a compose project

[Service]
WorkingDirectory=%h/projects/board
ExecStart=/usr/bin/docker compose --ansi never up --build
ExecStop=/usr/bin/docker compose stop
Restart=on-failure
TimeoutStartSec=900

[Install]
WantedBy=default.target
```

`%h` is the home. Then:

```sh
docker compose down                     # if it was started by hand
systemctl --user daemon-reload
systemctl --user enable --now board
systemctl --user status board           # is it running
journalctl --user -u board -n 50 -a     # what every service printed; -a is needed to show it
systemctl --user restart board          # after changing the compose file or the code
systemctl --user disable --now board    # stop it, and stop it starting
```

`docker compose ps`, `logs` and `exec` work in the project's folder as before. To remove the project's containers for good, `disable --now` it and then `docker compose down` there.

It starts when this computer does, keeps running after the user signs out, and is started again if it fails. After the computer is rebuilt it pulls and builds its images again and finds its volumes with their data, with no step by anyone. *Why a unit and not `restart: always`:* a restart setting is kept in Podman's own list, and nothing reads that list when the computer starts.

## A container that is always on

One container by itself is a Podman unit file. Write `~/.config/containers/systemd/cache.container`:

```ini
[Unit]
Description=cache, in a container

[Container]
Image=docker.io/library/redis:7-alpine
Volume=cachedata:/data
PublishPort=127.0.0.1:6379:6379

[Service]
Restart=always
TimeoutStartSec=900

[Install]
WantedBy=default.target
```

Then:

```sh
systemctl --user daemon-reload
systemctl --user start cache            # the first start pulls the image
systemctl --user status cache
journalctl --user -u cache -n 50
systemctl --user restart cache          # after changing the file: daemon-reload first
systemctl --user stop cache
```

The file's name gives the service its name: `cache.container` is `cache`. There is no `enable` step: the `[Install]` part of the file is what makes it start with the computer, and `systemctl --user is-enabled cache` answers `generated`, which is right. To remove it, stop it, delete the file and run `systemctl --user daemon-reload`. If `start` says the unit is not found, the file has a mistake; this shows it:

```sh
/usr/lib/systemd/user-generators/podman-user-generator --dryrun
```

What goes in `[Container]`, for the options of `docker run`:

| `docker run` | In the file |
| --- | --- |
| the image | `Image=docker.io/library/redis:7-alpine`, with the registry written out |
| `-v name:/path` | `Volume=name:/path` |
| `-v /a/folder:/path` | `Volume=/a/folder:/path`; `%h` is the home, `%t` the runtime folder |
| `-p 8080:80` | `PublishPort=8080:80` |
| `-e KEY=value` | `Environment=KEY=value` |
| `--env-file FILE` | `EnvironmentFile=%h/projects/shop/env` |
| the command after the image | `Exec=redis-server --appendonly yes` |
| `--secret name` | `Secret=name` |

An image built from the user's own Dockerfile needs a second file beside it, so the image is built again when it is gone. `~/.config/containers/systemd/shop.build`:

```ini
[Build]
ImageTag=localhost/shop
SetWorkingDirectory=%h/projects/shop
```

and in `shop.container`, `Image=shop.build`. The Dockerfile is `~/projects/shop/Dockerfile`. After changing the code: `systemctl --user daemon-reload`, `systemctl --user restart shop-build shop`.

## A container on the web

**First find out whether this computer serves web pages at all:** run `team-box-web status`. When it says "this computer serves no web pages", nothing in this section applies: there is no web address, no nginx of the user's own, and no sign-in header. A container there is reached from this computer by a published port, and from the user's own computer through an SSH tunnel: see "Published ports". Everything else in this skill is the same on such a computer.

The user's own web server, nginx, passes requests for a path to the container. Read the `team-box-web` skill's "Run an app" first: this is the same thing with the program in a container, and the address, the nginx lines and the checks are the same.

**The container listens on a Unix socket in a folder shared with it, never on a published port.** *Why:* a published port can be reached by every user of this computer, going around the front door and the user's nginx, and two users can pick the same port. The runtime folder can be opened by its owner alone.

The examples use an app named `shop`, a user `alex` whose number is `1001`. Get the real values with `id -un`, `id -u` and `echo $XDG_RUNTIME_DIR`.

1. The program in the image listens on `/run/shop/shop.sock`. The web skill's table says how each server is told to; for example gunicorn takes `--bind unix:/run/shop/shop.sock`.

2. The folder `/run/shop` in the container is the folder `shop` in the user's runtime folder. `~/.config/containers/systemd/shop.container`:

```ini
[Unit]
Description=shop, in a container

[Container]
Image=shop.build
Volume=shopdata:/data
Volume=%t/shop:/run/shop
UserNS=keep-id:uid=1000,gid=1000

[Service]
ExecStartPre=/usr/bin/mkdir -p %t/shop
Restart=always
TimeoutStartSec=900

[Install]
WantedBy=default.target
```

with `shop.build` as in the section above.

3. `UserNS=keep-id:uid=1000,gid=1000` is for an image whose program does **not** run as root: put the number of the image's own user in both places (the Dockerfile's `USER` says who, and `docker run --rm IMAGE id` prints the number once the image is built). It makes that user the same as the user outside, so nginx can open the socket the program makes. **Leave the line out when the program runs as root in the container**, which is already the user outside. Without the right choice the socket belongs to a number nginx may not use, and the address answers "bad gateway".

4. Start it and try it by itself:

```sh
systemctl --user daemon-reload
systemctl --user start shop
ls -l $XDG_RUNTIME_DIR/shop/shop.sock        # there, and owned by the user
curl --unix-socket $XDG_RUNTIME_DIR/shop/shop.sock http://localhost/shop/
```

5. Tell nginx, inside `server { }` in `~/.config/team-box/nginx/nginx.conf`, then `team-box-web reload`:

```nginx
    location /shop/ {
      proxy_pass http://unix:/run/user/1001/shop/shop.sock;
      proxy_http_version 1.1;
      proxy_set_header Host $host;
      proxy_set_header X-Forwarded-For $remote_addr;
      proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
    }
```

These are the fewest lines that work. Use the web skill's location for the app's shape, whole, with one change: the path of the socket has one more folder, `/run/user/1001/shop/shop.sock`. Everything there applies as written: the other proxy lines, the cookie lines, `try_files` for the app's own files, and the two `if` lines that keep an address for signed-in users.

In a compose file the same is:

```yaml
services:
  web:
    build: .
    userns_mode: "keep-id:uid=1000,gid=1000"
    volumes:
      - ${XDG_RUNTIME_DIR}/shop:/run/shop
      - shopdata:/data
volumes:
  shopdata:
```

with `ExecStartPre=/usr/bin/mkdir -p %t/shop` added to the `[Service]` part of the project's unit, and no `ports:` for the web service. `userns_mode` follows the same rule as `UserNS` in step 3.

**The container sees the visitor's real address** in the header `X-Forwarded-For`, which nginx sets. Through a published port it would see an inner address instead.

**The container is told who is visiting.** When the visitor is signed in to this computer's web pages, the request carries the header `X-Team-Box-User` with their username, exactly as for any app behind the user's nginx; nothing more is needed in the container. A visitor who is not signed in has no such header.

```python
user = self.headers.get("X-Team-Box-User")    # "sam", or None for a visitor who is not signed in
```

The web skill's "An app that knows who is visiting" has the rules. Try it on the socket: `curl -H 'X-Team-Box-User: sam' --unix-socket $XDG_RUNTIME_DIR/shop/shop.sock http://localhost/shop/`.

## Published ports

`-p 8080:80` or `ports:` makes the container answer on a port of this computer.

- **It is open to every user of this computer**, as any local port is, and to nobody on the internet: the computer lets nothing in but SSH and the web's front door. Tell the user so before publishing one for anything private.
- Write `127.0.0.1:8080:80` to keep it to this computer's own address, which is still every user here.
- Two users cannot use the same port. If "address already in use", pick another.
- To reach it from the user's own computer, an SSH tunnel: `ssh -L 8080:localhost:8080 alex@<this computer>`.
- For anything meant for the web, use the socket way above and no port.

## Sign in to a registry

```sh
docker login                    # Docker Hub; asks for the username and password or token
docker login ghcr.io            # another registry
docker logout
```

The sign-in is kept in `~/.docker/config.json`, in the home, so it lasts through a restart and is used by `docker` and by `docker compose` alike. It is a password in a file only the user can read: use a token made for the purpose where the registry offers one.

## The team folder in a container

`/srv/team`, the folder everyone shares, is closed inside a container unless one flag is given:

```sh
docker run --rm --group-add keep-groups -v /srv/team:/team alpine ls /team
```

*Why:* the folder is open to the `team` group, and a container starts without the user's other groups. In a unit file it is `GroupAdd=keep-groups`; in a compose file, `group_add: ["keep-groups"]`.

## After a restore

- **The user's home was restored to an earlier time**: volumes hold what they held then. Containers run from a unit come back by themselves. A volume made after that time is gone, and is made new and empty the next time its name is used.
- **The computer was rebuilt**: images are gone and are pulled or built again. Volumes are there with their data. A container or project run from a unit starts by itself. One that was started by hand is not running: start it again from its file.

This is why a container is defined by a file in the home.

## When something goes wrong

| What is seen | What it is |
| --- | --- |
| "disk quota exceeded" on a pull, a build or a start | the user's quota is full: see "Disk, memory and cores" |
| A container is gone after the computer restarted | it was not run from a unit: see the two "always on" sections |
| "rootlessport cannot expose privileged port 80" | a port below 1024: use one from 1024 up |
| "bad gateway" at the web address | the socket is not there or not the user's: step 3 and 4 of "A container on the web" |
| A pull says "toomanyrequests" | Docker Hub's allowance for this computer's address is used up: `docker login` |
| A build fails at a line with `--mount` or another BuildKit feature | Podman's builder does not have it: write the step without it |
| "Permission denied" on `/srv/team` in a container | "The team folder in a container" |
| Every `docker` command says "invalid internal status" | signing out and in again clears it; if not, tell the admin |

## When it needs the admin

None of the above does. These do, and the user must ask the admin:

- A container reachable from the internet on a port of its own. Only the web's front door is open, and the socket way goes through it.
- A port below 1024.
- More disk, memory or cores than the user has.
- A message that the user has no place for containers, or that `/data/containers/<username>` does not exist.
