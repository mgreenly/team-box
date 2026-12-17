# The team folder and the programs

Rules for the folder everyone on the box shares, what each home starts with, and the programs the box installs, with their reasons.

## The team folder

- **Every box has one shared folder, `/srv/team`, and every person is on the team.** The name is the same on every box. add-user puts each person in the group `team`; there is no second team and no person outside it. *Why:* people on one box work together, and their agents need one place that holds the same context, tools and data for all of them.
- **It is a subvolume of the data volume, `/data/team`, protected like a home**: hourly snapshots in `/data/snapshots/team/`, which every member can read, and hourly backups to S3 with the same retention and the same things left out. A restore of the box brings it back. *Why:* what the team shares is worth at least what one person keeps.
- **It belongs to an account named `team` that nobody can sign in as, and to that account's group.** The folder is closed to everyone else (`2770`). New folders inside take the group from it, and a default ACL keeps what one person makes writable by the rest, whatever their umask. *Why:* without both, the first person with a private umask leaves files the others cannot change.
- **No person can be named `team`.**
- **Root writes nothing in it.** The folder is started, and its first commit made, as the `team` account. *Why:* root following a path in a folder users control is how a user becomes root.
- **It starts once, from `box/team/seed/`, as a git repository**: an `AGENTS.md` that says how the folder works, and `data/`, `bin/` and `repos/`, none of which are kept in git. From then on it is the team's own; nothing here updates it. `/etc/gitconfig` lists the folder and `repos/*` as safe, since git refuses a repository another user owns.
- **`/srv/team/bin` is last on everyone's `PATH`**, set in `/etc/profile.d/team-box.sh`. *Why last:* this is a security rule, against shadowing. Admins use `sudo` without a password, so a member who could put an `ls` of their own in front of the system's could become root the next time an admin typed it. Last, a program there can add a command and never replace one. Do not move it forward. It is a default and not a lock: a person can reorder their own `PATH`, and one who puts the team folder first lets any member run programs as them, which for an admin means as root. A command run over SSH without a login shell does not read that file, and does not have the folder on its `PATH`.
- **It has no quota.** *Why:* nobody asked for one, and a limit the whole team hits stops everyone at once.
- **A restore of the box gives the `team` account the numbers it had.** If one of them is taken on the new machine, the files are handed to the new numbers. *Why:* a backup records owners by number.

## What a home starts with

- **`AGENTS.md`, from `box/team/home/`**, which an agent started in the home reads first: who it is working for, to read the team folder's `AGENTS.md`, and where the browser is. `~/.gemini/AGENTS.md` links to it, for Gemini and Antigravity. Written once, when the user is added, and the person's own from then on.
- **The skills in `skill/`, linked into `~/.agents/skills` and `~/.claude/skills`**: `team-box`, for the home, the database and the team folder; `team-box-web`, for the person's own web server, the pages they keep for the box's users, and signing a browser in; and `team-box-containers`, for building and running containers. *Why both folders:* agents do not agree on where skills live. They are links to one copy the system holds, made as the person, so root follows no link in a home. A restore of the box makes them again.

## The programs

- **From Debian: the compilers (`build-essential`), `git`, `tree` and Chromium**, for an agent's headless browser. No display is installed.
- **From Debian too, on a box that serves web pages: nginx**, which each person runs a server of their own with when they choose to: see [web.md](web.md). And `qrencode`, which draws the sign-in link for a phone's camera: see [web-sign-in.md](web-sign-in.md).
- **From Debian too: PostgreSQL**, its programs only. Each person runs a cluster of their own with them when they choose to: see [database.md](database.md).
- **From Debian too: Podman, with the `docker` command and Docker Compose.** Each person builds and runs containers of their own with them: see [containers.md](containers.md).
- **From their vendors' apt repositories: Claude Code (the `latest` channel), Node 26 and Rex.** *Why not Debian's Node:* Debian 13 carries Node 20, a line its makers no longer support.
- **Codex is its release archive from GitHub**, unpacked whole in `/opt/codex`, with its programs linked in `/usr/local/bin`. *Why:* it has no repository, and it finds its helpers beside the name it was started by. ChatGPT's SSH connection runs `codex` on the computer it signs in to, and fails without it.
- **Each vendor is checked before anything of theirs is installed.** A signing key is accepted only when its fingerprint is the one written in `team-box-programs`; the Codex archive only when it matches the digest its release publishes. Codex is not pinned to a version, so its check proves the download is what GitHub published, not who made it.
- **`team-box-programs` installs them when the box is built and brings them up to date once a day.** Each program is handled on its own. *Why:* these move fast, and the desktop apps that connect expect current ones.
- **A program that cannot be installed does not fail the build.** The daily run tries again, and status says so until it has worked. *Why:* one vendor's outage should not cost a box.
- **Rex's system services are masked.** Its package ships one server shared by every user, and a sign-in of its own outside SSH. Each person runs their own server instead, with `rex server install` or `rex server start`.
- **Signing in to each program is the person's own.** The box writes no configuration for any of them.
- **The root disk is 20 GB**, where the image's own is 8. *Why:* the programs take about 3 GB, and an update holds the old and the new for a moment.
