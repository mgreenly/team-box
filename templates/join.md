# Joining {{NAME}}

These are instructions for an AI agent helping {{USER}} sign in to a shared computer over SSH for the first time. A person without an agent can follow them too.

- Computer: `{{HOST}}`
- Username: `{{USER}}`
- The computer's fingerprint: `{{FINGERPRINT}}`
- This invite works until {{EXPIRES}}.

The admin sent {{USER}} a temporary password on its own. The agent must never ask for it, see it or type it: {{USER}} types it, in step 2, in their own terminal.

Work through the steps in order. The commands are for macOS, Linux and Windows. On Windows, use PowerShell.

## 1. Make a key for this computer

Make a key used only for this computer, without a passphrase, so the agent can test it in step 4 without anyone typing anything. Skip this step if `~/.ssh/{{KEY}}.pub` already exists.

macOS and Linux:

```sh
mkdir -p ~/.ssh && chmod 700 ~/.ssh
ssh-keygen -t ed25519 -N "" -C "{{USER}}@{{NAME}}" -f ~/.ssh/{{KEY}}
```

Windows PowerShell:

```powershell
New-Item -ItemType Directory -Force "$HOME\.ssh" | Out-Null
ssh-keygen -t ed25519 -N '""' -C "{{USER}}@{{NAME}}" -f "$HOME\.ssh\{{KEY}}"
```

This makes two files. `{{KEY}}` is the private half: it never leaves this computer and is never shown to anyone. `{{KEY}}.pub` is the public half, sent in step 2.

## 2. {{USER}} sends the public key, with the password

Give {{USER}} this one command to run in their own terminal. Do not run it yourself: it asks for the password.

macOS and Linux:

```sh
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password {{USER}}@{{HOST}} < ~/.ssh/{{KEY}}.pub
```

Windows PowerShell:

```powershell
Get-Content "$HOME\.ssh\{{KEY}}.pub" | ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password {{USER}}@{{HOST}}
```

Tell {{USER}} what to expect:

- The first time, SSH shows the computer's fingerprint and asks whether to continue connecting. Step 3 is about that question.
- It asks for the password. They paste the password the admin sent and press Enter. Nothing shows while they type: that is normal.
- It ends with "Your key is saved". Anything else means it did not work. The password still works, so they can run it again.

## 3. Check the fingerprint

Before {{USER}} answers that question, they compare the fingerprint SSH shows, the text starting `SHA256:`, with this one:

```
{{FINGERPRINT}}
```

- If they are the same, answer `yes`.
- If they differ, answer `no` and stop. They have not reached the right computer, and must tell the admin.
- If SSH warns instead that the remote host identification has changed, stop and tell the admin.

## 4. Test the key

Run this yourself:

macOS and Linux:

```sh
ssh -i ~/.ssh/{{KEY}} -o IdentitiesOnly=yes -o BatchMode=yes {{USER}}@{{HOST}} true
```

Windows PowerShell:

```powershell
ssh -i "$HOME\.ssh\{{KEY}}" -o IdentitiesOnly=yes -o BatchMode=yes {{USER}}@{{HOST}} true
```

It answers "You are in". This first sign-in with the key finishes joining, and from then on the password no longer works. Run again later, the same command prints nothing and ends without an error: joining was already finished.

If it fails instead, the password still works. Check that step 2 sent `{{KEY}}.pub` and that it said "Your key is saved", then go back to step 2. If it keeps failing, or the invite has run out, {{USER}} asks the admin to invite them again.

## 5. Add a short name

Add this entry to `~/.ssh/config` (on Windows, `$HOME\.ssh\config`), creating the file if there is none. Put it above any `Host *` or `Match` line, because SSH takes the first value it finds for each setting. If an entry `Host {{NAME}}` is already there, replace it.

macOS and Linux:

```
Host {{NAME}}
  HostName {{HOST}}
  User {{USER}}
  IdentityFile ~/.ssh/{{KEY}}
  IdentitiesOnly yes
```

Windows: the same, with `IdentityFile ~/.ssh/{{KEY}}` unchanged; Windows' SSH reads `~` too.

Check it: `ssh {{NAME}} true` must finish without an error and without asking anything.

## 6. Tell {{USER}}

Tell them they are in, and that from now on they connect with:

```
ssh {{NAME}}
```

On the computer, their home holds an `AGENTS.md` for the agent they start there, and a guide for AI agents at `~/.agents/skills/team-box`: snapshots, backups and space. The folder `/srv/team` is shared with everyone else on the computer. If they ever lose this key, or move to a new computer, they ask the admin to invite them again.
