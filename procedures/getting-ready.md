# Getting ready

What the admin's computer needs before any other procedure. Do the parts that are missing, in order. Check each with the command given before moving on.

This repo runs on Linux, on macOS, and on Windows inside WSL. On Windows, open the WSL terminal and work there.

## 1. The tools

Check each one:

```sh
bash --version
git --version
ssh -V
aws --version
```

If `aws` is missing or older than version 2, install AWS CLI version 2 from AWS's own instructions: <https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html>. The others come with macOS and with every common Linux; on Debian or Ubuntu, `sudo apt install git openssh-client` adds what is missing.

## 2. An AWS profile

A profile is a name on this computer that stands for a way to sign in to one AWS account. Every script takes it as `--profile NAME`, until this checkout remembers it (see the last section). The profile stays on this computer; it is never copied to the box.

List the profiles this computer already has:

```sh
aws configure list-profiles
```

If the admin's profile is listed, check it works:

```sh
aws sts get-caller-identity --profile NAME
```

It prints the account number when it works. If it says the token has expired, sign in again:

```sh
aws sso login --profile NAME
```

This opens a browser page. The admin approves it there, then the check above works.

If there is no profile yet, ask the admin how they sign in to AWS:

- **Through a sign-in page their organization gave them** (an "AWS access portal" address). Run `aws configure sso`, and answer its questions: the portal address, the region of the portal, then pick the account and the role with administrator access. Give the profile a short name when asked. Then check it as above.
- **With an access key** (two values, a key id and a secret). Run `aws configure --profile NAME` and enter them, with the region to build in.
- **They have no AWS account, or cannot sign in.** Stop here. Creating an account, or getting access to one, is theirs to do with whoever pays for it: <https://aws.amazon.com/>.

The profile needs wide rights: the build creates a network, a machine, a bucket, a role and more. A profile with administrator access is the simple choice. Setup checks the rights before it creates anything.

## 3. The region

The region is where in the world the box is built, such as `us-east-1`. If the profile names one, it is used. See what the profile names with:

```sh
aws configure get region --profile NAME
```

If it prints nothing, ask the admin which region to use, one near the people who will use the box, and pass it to every script as `--region NAME`.

## 4. An SSH key

An SSH key is how a person proves who they are to the box. It has two halves: a private file that never leaves their computer, and a public line that is safe to share. The box only ever gets the public line.

See whether the admin has one:

```sh
ls ~/.ssh/*.pub
```

If a file is listed, such as `~/.ssh/id_ed25519.pub`, that is the public key. If none is, make one:

```sh
ssh-keygen -t ed25519
```

Press Enter to accept where it is saved. A passphrase is optional; it protects the key if the computer is stolen. The public key is then `~/.ssh/id_ed25519.pub`.

If the key is kept anywhere other than `~/.ssh/`, SSH does not find it by itself. Until it is told, every script needs `--ssh-key` with the path of the private half, and the person adds `-i` with that path when they connect. To tell SSH once, the person adds an entry to `~/.ssh/config` on their own computer when the box is up, naming the box's address and, if it has one, its name, exactly as setup printed them:

```
Host 203.0.113.10 box.example.com
  IdentityFile ~/keys/box_ed25519
  IdentitiesOnly yes
```

`Host` must name the address itself: the scripts connect to the address, so a nickname would not apply to them. The person edits this file themselves; no script changes it.

Every other user of the box gets their own key on their own computer when they join: the join block from [add-user.md](add-user.md) has their agent make it. If a user sends the admin a key instead, it is the public line, the contents of the `.pub` file. Never accept or send a file without `.pub`: that is the private half.

## What this checkout remembers

Once a script has found a deployment in the account, it writes the profile, the region and the deployment name into `.team-box.local` at the top of this checkout. Git ignores the file. Later scripts use what it holds for any of the three not given as an option, and each says what it is using, so `--profile`, `--region` and `--deployment` can be left out. Destroying everything of that deployment removes the file.

It holds only those three: everything else is read from the account. Giving another `--profile` ignores the file for that run; giving `--region` or `--deployment` overrides that one value. A run that finds a deployment remembers it in place of the last one. A fresh clone has no file, and every script works as before with the options.
