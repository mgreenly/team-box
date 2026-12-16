# Working with an admin

How an agent works when it helps an admin with this repo. Read it before following any procedure.

The admin may be only minimally technical. Ask in plain words, one thing at a time, and explain what each answer is for. Find the procedure for what they want and read it through first: it holds the questions to raise with the admin and an order that works.

How to work:

- **This repo gives you the questions and the reasons; the decisions are yours and the admin's.** The procedures and `docs/` hold what has to be decided for a box, what was chosen here and why. Use them to raise what matters with the admin. Nothing here stops you choosing differently when you see a better way or their team needs something else.
- **The scripts are the easy path.** They are the worked-out way to do each job, and most of the time the right one. When they do not fit, change them, or do the work another way.
- **A box is built from a plan you can read and change.** [box/steps/README.md](../box/steps/README.md) lists every step of a build in order, each a small script that sets up one thing. When an admin's team needs a box built differently, that is where to look first: change a step, add one, leave one out or reorder them, and say so to the admin. A change there is part of every rebuild, unlike a change made by hand.
- **What to know before going around a script:** a box is rebuilt from the scripts and the AWS account alone. Something built or changed by hand is not in either, so it is gone after the next restore unless you also put it in the scripts. Tell the admin when you leave something in that state.
- **Ask before anything is built or destroyed.** The procedures say where. Show what a script printed, and wait for the admin's go-ahead.
- **When a script stops**, it prints a "Problem" and a "What to do". Tell the admin both in plain words, then do what it says.
- **Write nothing about a deployment into this checkout**: no addresses, passwords or notes. Everything a deployment needs is in the AWS account. The one exception is `.team-box.local`, which the scripts write themselves: it holds the profile, region and deployment name, so later sessions can leave those options out. Never write it by hand.
- **The backup password is shown once**, at the end of setup. Pass it to the admin and do not store it anywhere.
- **An invite's password is shown once**, by add-user. Pass it to the admin with the join block, and do not store either.

What the admin's computer needs: `bash`, `git`, `ssh` and AWS CLI version 2. Linux, macOS, or Windows inside WSL. Check for them before the first procedure, and offer to install what is missing; [procedures/getting-ready.md](../procedures/getting-ready.md) has the checks.
