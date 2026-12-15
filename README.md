> [!WARNING]
> This is unsupported AI slop.

# team-box

A team's shared Linux server, built for working with AI agents. It runs on AWS, in your own account.

You don't set it up yourself. Your own agent reads this repo, builds the server and looks after it for you.

## What you get

- Sign-in by SSH key only, and new people join by invite
- Hourly snapshots of every home
- Hourly backups to S3
- A lost machine rebuilt from your AWS account
- A shared pool of memory and cores, with a ceiling for each person
- A folder the whole team shares
- Claude Code, Codex, Rex, Node, a headless browser, compilers and git
- A move to a bigger or smaller machine without losing anything

[docs/](docs/) has the details.

## Why use this repo

An agent can build a server without it. But an agent builds only what it is asked for, and most people do not know everything to ask for. The server runs, and the gaps show up later: a backup that cannot be restored, one program using all the memory, no way to rebuild the machine if it is lost.

This repo puts those questions in front of the agent. It holds what has to be decided for a server like this, what was chosen here and why, and scripts for the work. The agent uses it to raise what matters with you, and to build what you decide.

## Using it

You need an AWS account, and a computer with `git`, `ssh` and the AWS CLI: Linux, macOS, or Windows with WSL.

1. Fork this repo, then clone your fork. A plain clone works too, but a fork gives your own changes a place to live.
2. Open it with an AI coding agent that reads `AGENTS.md`.
3. Tell it what you want: "set up a new box", "add a user", "check the backups", "is the box big enough?", "restore the box".

The agent asks a few questions, shows what it will do and what it will cost, and waits for your go-ahead before it builds or destroys anything.

The server is yours to change. [docs/](docs/) describes what gets built, the rules it follows and why, and what is not built yet. The steps the agent follows are in [procedures/](procedures/).
