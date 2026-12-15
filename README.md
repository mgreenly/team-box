> [!WARNING]
> This is unsupported AI slop.

# team-box

A shared Linux computer on AWS for a small team, set up and looked after by an AI agent on the admin's behalf.

Every person gets their own home, and the team gets one folder they all share. Both are snapshotted hourly on the box and backed up hourly to S3, so a deleted file, a whole home, or the whole machine can be brought back. Anyone with access to the AWS account can restore a lost box from the account alone.

Everyone shares the machine's memory and cores, with some memory reserved for the system and a ceiling on what any one person can take, so one runaway program costs only its owner. The box reports how full it gets, and moves to a bigger or smaller machine without losing anything.

The box comes with what people and their AI agents connect with: Claude Code, Codex, Rex, Node, a headless browser, compilers and git, kept up to date daily.

## Using it

You need an AWS account, and a computer with `git`, `ssh` and the AWS CLI: Linux, macOS, or Windows with WSL.

1. Clone this repo.
2. Open it with an AI coding agent that reads `AGENTS.md`.
3. Tell it what you want: "set up a new box", "add a user", "check the backups", "is the box big enough?", "restore the box".

The agent asks a few questions, shows what it will do and what it will cost, and waits for your go-ahead before it builds or destroys anything.

[docs/](docs/) describes what gets built, the rules it follows and why, and what is not built yet. The steps the agent follows are in [procedures/](procedures/).
