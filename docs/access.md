# Signing in and invites

Rules for how people reach the box and how a new user joins, with their reasons.

- **SSH is by key**, root cannot sign in, and admins use `sudo` without a password, because no user has one. Keys are read from `~/.ssh/authorized_keys` alone. *Why:* removing that one file is enough to remove every key a user has.
- **A password is accepted only for a user whose invite is pending, and only to enrol a key.** Every such session runs `team-box-enrol` in place of a shell, with no forwarding of any kind. The first sign-in with the enrolled key locks the password for good. An invite that is not finished in 24 hours ends, and takes any enrolled key with it, since a key never proven must not become a login. *Why:* a user who is not technical should only have to follow what the admin sends, never send anything back.
- **The accepted risk of an invite:** whoever gets both the password and the join block within the 24 hours can enrol their own key and take that account. It is accepted because the window is short, it needs two messages sent by different routes, and the real user always finds out: their password stops working, and they go to the admin, who locks the account. Inviting an admin this way needs the admin's explicit agreement, since the account then reaches everything.
- **The invite password is 16 random characters from `pwgen -s -B`**, about 90 bits. *Why:* guessing it over the network is hopeless, and users copy and paste it.
- **Invites change group membership, never sshd's settings.** *Why:* sshd reads group membership at every sign-in, while a reload makes it stop listening for a moment, cutting off whoever connects then.
- **The steps of an invite that need root go through `team-box-enrol-helper`**, which any user may run by `sudo` with no arguments. It acts only on the user who ran it, and only while their invite is pending.
