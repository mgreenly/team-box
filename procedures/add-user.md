# Add a user

Gives one more person an account on the box. Takes a few seconds.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## 1. Ask the admin

- **The new user's username**: lowercase letters, digits and dashes, starting with a letter.
- **Their SSH public key.** The new user makes it on their own computer ([getting-ready.md](getting-ready.md), "An SSH key") and sends the admin the public line, the contents of their `.pub` file. Save it to a file, or pass the line itself in quotes.
- **Whether they are an admin.** An admin can do anything on the box, including reading everyone's files. Default: no.
- **A space limit**, such as `20G`. If the admin names none, leave `--quota` out: the user gets the limit chosen at setup, which is no limit unless one was given then. `--quota none` gives no limit even when setup chose one.

## 2. Add them

```sh
scripts/add-user --profile NAME --user alex --key alex.pub
```

Add `--admin` for admin rights and `--quota 20G` for a limit.

## 3. Report

Give the admin the `ssh` line it prints, to pass on to the new user. If the new user keeps their key outside `~/.ssh/`, they add `-i` and the path of its private half.

The new user's home is its own space on the data volume. Snapshots and backups cover it from the next hourly run, with nothing else to do. A guide for looking after their own home, written for whichever AI agent they use, is already in their home at `~/.agents/skills/team-box`.

If the admin wants to be sure, have the new user connect once and say whether it worked.

## Notes

- The scripts connect to the box as the first admin, with the SSH key on this computer. Another admin running this adds `--as THEIR-NAME`.
- Removing a user and changing a limit are not built yet.
