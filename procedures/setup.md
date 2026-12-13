# Setup

Stands up a new box. The whole procedure takes about ten minutes, most of it waiting for the build in step 5.

Follow the steps in order. Do not create or change anything in AWS by hand: the script does all of it, so the same answers always give the same box.

## 1. Get ready

Follow [getting-ready.md](getting-ready.md) until the admin has a working AWS profile and an SSH public key.

## 2. Ask the admin

Required:

- **The AWS profile name.**
- **The region**, only if the profile names none.
- **The first admin's username** on the box: lowercase letters, digits and dashes, starting with a letter. Usually their own short name.
- **The first admin's SSH public key**: the path of their `.pub` file, usually `~/.ssh/id_ed25519.pub`. If it is anywhere other than `~/.ssh/`, the private half, the same path without `.pub`, is not where SSH looks by itself: add `--ssh-key` with that path to this and every other script, or they cannot sign in to the box.

Optional. Mention each once, with its default, and take the default unless the admin wants otherwise:

| What | Option | Default |
| --- | --- | --- |
| A name for this box. It labels everything, so one account can hold several boxes. | `--deployment` | `team-box` |
| A domain name for the box, such as `box.example.com`. | `--domain` | none; the box is reached by its address |
| The machine type. | `--instance-type` | `t3.small`: 2 processors, 2 GB memory |
| The size of the data volume that holds every home, in GB. It cannot be grown later by this repo. | `--volume-size` | `50` |
| The addresses allowed to connect by SSH. | `--ssh-range` | `0.0.0.0/0`: anywhere; only people with a key get in |
| A space limit for each new user, such as `20G`. | `--default-quota` | none |

## 3. Confirm where it will be built

```sh
scripts/check-profile --profile NAME
```

Add `--region NAME` if the profile names none. If a domain was given, add `--dns`: it then also checks that the profile may look up DNS zones and create a record. It does not look at the domain itself; step 4 does.

Show the admin the account number and region it prints (the "Signed in" line is for you; it names the role the profile uses), and have them agree that this is where the box should be built. Do not go on without their agreement.

If it reports missing permissions, stop. Tell the admin what it said: the profile cannot build the box, and they need one with administrator access, or need whoever runs the account to add the listed permissions.

## 4. Show the plan

Run setup without `--yes`. It creates nothing.

```sh
scripts/setup --profile NAME --admin-user NAME --admin-key ~/.ssh/id_ed25519.pub
```

Add the options the admin chose. Show the admin all of what it prints: what will be created, where, and the rough monthly cost. If a domain was given, the plan says whether the DNS record will be created. If it will not be, tell the admin plainly: this AWS account does not manage that domain, so the box will be reached by its address, and the name works only if they own the domain and have whoever manages it point it at the address. A made-up name cannot work.

Ask for a go-ahead. Build only after the admin gives one.

## 5. Build

Run the same command with `--yes` added.

```sh
scripts/setup --profile NAME --admin-user NAME --admin-key ~/.ssh/id_ed25519.pub --yes
```

It creates everything, waits until the box has set itself up and taken its first backup, then signs in and checks it. Let it run; do not interrupt it.

## 6. Report

When it ends with "The box is up", give the admin, exactly as printed:

- **The address**, and the name if there is one.
- **How to connect**: the `ssh` line. It uses the name only when the DNS record was created; otherwise it uses the address, which always works.
- **The backup password.** It is printed this once. Tell the admin to store it somewhere safe, such as a password manager. It opens the backups without the box. A copy stays in the AWS account, in Secrets Manager, so losing it is not fatal while they can sign in to the account.
- If the plan said no DNS record would be created: the address to point the name at. They create an A record for the name, with that address, wherever the domain is managed. The name works only after they do, and only if the domain is one they really own.

Then have the admin connect once with the `ssh` line to see that it works. The first time, SSH asks whether to trust the box; answering yes is right.

Suggest [verify.md](verify.md) next: it proves that backup and restore really work. Further users are added with [add-user.md](add-user.md).

## When setup fails

Every failure prints a "Problem" and a "What to do". Tell the admin both in plain words, and do what it says.

- **Before the build starts**, nothing was created. Fix what it names and run the step again.
- **During the build**, setup removes everything it created and says so. Nothing is left in the account. Fix the cause and start again from step 4.
- **"The box is up" but it could not sign in.** The box is built and stays. The cause is on this computer: the private half of the key is not here, or this computer's address is outside `--ssh-range`. Its message says how to check.

If the cause of a build failure is unclear, run step 5 again with `--keep-failed` added. The failed build then stays, and AWS's own report of what failed is printed. Afterwards remove it with the "destroy everything" level of [teardown.md](teardown.md).

## What setup creates

All of it is tagged `team-box-deployment` with the deployment name, in two CloudFormation stacks:

- `NAME-base`: a small network of its own, a fixed public address, a private S3 bucket for backups, the backup password in Secrets Manager, the role the box uses to reach the bucket, the deployment's settings in Parameter Store, and the DNS record when the account holds the zone.
- `NAME-machine`: the machine and its encrypted data volume.

The split is what lets the machine be destroyed and rebuilt while the backups and the address stay.
