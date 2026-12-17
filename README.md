> [!WARNING]
> This is unsupported AI slop.

# team-box

A shared Linux server, built for a team working with agents.

Have your agent check out this repo and walk you through the setup.

## Features

- **Locked down**: no passwords, no root login, and nothing open to the internet except SSH and, if you want it, web pages
- **Snapshots**: users restore their own files, without the admin
- **Backups**: stored in S3
- **Recovery**: fully verified to rebuild lost servers from S3
- **System resources**: CPU, disk and memory are protected from user actions
- **User resources**: shared, and degrade together
- **Team folder**: a place for shared team context
- **Agent tools**: Claude, Codex, Rex, Node, Chrome
- **Databases**: each user can turn on a PostgreSQL of their own, backed up with their home
- **Web pages**: each user can turn on a web server of their own, at `https://<username>.<box-name>/`, and keep pages for the box's users only, who sign in by approving a code from their SSH session
- **Containers**: each user builds and runs their own with the `docker` and `docker compose` commands, on rootless Podman, with no daemon and nobody made root; volumes are backed up with their home
- **Agent skills**: let a user's agent help them, without the admin

## Why use this repo

An agent can build a server without it, but it builds only what it is asked for. This repo puts the right questions in front of it.

## Using it

You need an AWS account.

1. Fork or clone this repo.
2. Open it with your agent.
3. Tell it what you want: "set up a new box", "add a user", "restore the box".

It asks before it builds or destroys anything.

[docs/](docs/) has the details.
