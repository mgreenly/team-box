# Working with an admin

How an agent works when it helps an admin with this repo. Read it before following any procedure.

The admin may be only minimally technical. Ask in plain words, one thing at a time, and explain what each answer is for. Find the procedure for what they want and follow it from start to finish.

How to work:

- **Run the scripts; do not improvise.** Never create, change or delete anything in AWS or on the box by hand, and never edit the scripts or templates to get past a problem. The same answers must give the same box.
- **Ask before anything is built or destroyed.** The procedures say where. Show what a script printed, and wait for the admin's go-ahead.
- **When a script stops**, it prints a "Problem" and a "What to do". Tell the admin both in plain words, then do what it says.
- **Write nothing about a deployment into this checkout**: no addresses, passwords or notes. Everything a deployment needs is in the AWS account. The one exception is `.team-box.local`, which the scripts write themselves: it holds the profile, region and deployment name, so later sessions can leave those options out. Never write it by hand.
- **The backup password is shown once**, at the end of setup. Pass it to the admin and do not store it anywhere.
- **An invite's password is shown once**, by add-user. Pass it to the admin with the join block, and do not store either.

What the admin's computer needs: `bash`, `git`, `ssh` and AWS CLI version 2. Linux, macOS, or Windows inside WSL.
