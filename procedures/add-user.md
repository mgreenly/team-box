# Add a user

Gives one more person an account on the box, or invites an existing user again. Takes a few seconds.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## How joining works

The admin runs one command. It prints two things: a temporary password, and a join block, a page of instructions for the new user's AI agent. The admin sends the two to the new user **separately, by different routes**, such as the password by text message and the join block by email.

The new user pastes the join block into their agent. The agent makes them an SSH key and gives them one command, where they paste the password. That sends the box their public key. The agent then signs in with the key, which finishes joining: from that moment the password no longer works, and the user is an ordinary user who signs in with their key.

While the invite waits, the password gets the user nothing but that one step: no shell, no files, no forwarding. Password sign-in stays off for every other user. The invite ends by itself after 24 hours if the key was never used; any key sent with the password is then removed too.

**The accepted risk.** Someone who gets hold of both the password and the join block within the 24 hours can enrol their own key and take that user's account. The real user then finds the password no longer works and goes to the admin, who locks the account ([lock-user.md](lock-user.md)). The risk is accepted because the window is short, it needs both messages, and the real user always finds out. Sending the two by different routes is what keeps it small.

## 1. Ask the admin

- **The new user's username**: lowercase letters, digits and dashes, starting with a letter and not ending with a dash. On a box that serves web pages it is also the name of their web address, `<username>.<the box's name>`, so it is seen by anyone they share a page with.
- **Whether they are an admin.** An admin can do anything on the box, including reading everyone's files. Default: no.
- **A disk quota**: the most disk space their home can use, together with the images and containers they keep outside it, such as `20G`. If the admin names none, leave `--quota` out: the user gets the quota chosen at setup, which is no limit unless one was given then. `--quota none` gives no limit even when setup chose one.

**Inviting an admin.** If they are to be an admin, tell the admin plainly: whoever intercepts both messages becomes an admin, and can read everything on the box. The script stops until `--admin-invite` says the admin accepted this. The safer way is to ask the new admin for their SSH public key, the one line in their `.pub` file, and pass it with `--key FILE.pub`; no password or invite is involved then.

## 2. Invite them

```sh
scripts/add-user --profile NAME --user alex
```

Add `--admin --admin-invite` for an admin, and `--quota 20G` for a disk quota. With `--key FILE.pub` the user is added with that key instead and can connect at once; it prints the `ssh` line to give them.

## 3. Report

Give the admin, exactly as printed:

- **The password**, to send on its own.
- **The join block**, everything between the two marker lines, to send by another route. It is meant for the new user's AI agent, and a person without one can follow it too.
- **The time the invite ends.** If it passes before the user joins, run step 2 again: it sends a new password and starts the clock again.

`scripts/status` lists invites still waiting and how long each has left. Once the user signs in with their key, the invite disappears from the list.

The new user is on the team: the shared folder `/srv/team` is theirs to read and change, like everyone's. Their home is its own space on the data volume. Snapshots and backups cover it from the next hourly run, with nothing else to do. Like everyone, admins included, they share the machine under the same most memory, swap and cores ([limits.md](limits.md)), and they linger: what they leave running, and their own scheduled jobs, carry on while they are signed out, under their own maximums. They can turn on a PostgreSQL database of their own, with no admin; nobody has one until they do. On a box that serves web pages they can also turn on a web server of their own, at `https://<username>.<the box's name>/`, the same way. They can build and run containers with the `docker` commands, with nothing to turn on; it is Podman underneath, and gives nobody root. Guides written for whichever AI agent they use are in their home: `~/.agents/skills/team-box` for looking after their home and that database, `~/.agents/skills/team-box-web` for their web server, and `~/.agents/skills/team-box-containers` for containers.

## Invite someone again

A user who lost their key, moved to a new computer, or whose invite ran out, is invited again with the same command and no other options:

```sh
scripts/add-user --profile NAME --user alex
```

- **They never finished joining:** a new password and a new 24 hours. The old password stops working.
- **They were locked:** a new password and a new 24 hours, and everything they had set to run starts again at once, as it was: their database, their web pages, their own services. Tell the admin before inviting, since their pages are public again from that moment.
- **They have a working key:** the script stops first, because inviting them again **removes their keys at once** and ends their sessions. Tell the admin, and with their agreement add `--replace-keys`.

The scripts refuse to invite the admin they connect as: that would remove the key they use. Another admin does it, with `--as THEIR-NAME`.

## Notes

- The scripts connect to the box as the first admin, with the SSH key on this computer. Another admin running this adds `--as THEIR-NAME`.
- A box restored with [restore-box.md](restore-box.md) ends every pending invite. `scripts/status` names who must be invited again.
- Removing a user, changing a limit and changing admin rights are not built yet. To shut someone out, see [lock-user.md](lock-user.md).
