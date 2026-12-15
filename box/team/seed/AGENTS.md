# Team folder

This folder is the team's shared context. Everyone on the team, and every agent working for them, reads and writes here.

## Setup

Setup has not been done. Do this before any other work:

1. Ask what the team or business is called and what it does.
2. Replace this section with the name and that description.

If no one is there to ask, leave this section and carry on.

## How this folder works

- An agent loads the `AGENTS.md` of the folder it starts in and of every folder above it, never below. Put general context high and specialized context deep.
- An `AGENTS.md` is always read, so keep it short. Where there is more to say, give a summary and link to a file with the details.
- A section that says something has not been set up lists the steps to set it up. Leave it until a task needs it, unless it says to do it before other work.
- When the steps are done and you have checked the result works, replace the section as its last step says, and commit.
- Where a section says it needs another, set that one up first if it has not been.
- To add something the team will need later, write a section like that for it in the `AGENTS.md` of the folder it belongs to.
- To see who is on the team, run `getent group team`. No file lists them.
- `data/` holds the team's data. It is not kept in git.
- `bin/` holds programs the team shares, and is on everyone's `PATH`, after the system's own programs. It is not kept in git. A repository's `AGENTS.md` says how its program is installed here.
- `repos/` holds the team's source repositories. Read `repos/repos.md` before using or adding one.
- The folder is a git repository. Commit what you change, with a message that says what changed and why.
- The whole folder, `data/`, `bin/` and `repos/` included, is snapshotted every hour and backed up. The `team-box` skill says how to get a file back.
