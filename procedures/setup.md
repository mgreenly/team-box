# Setup

Stands up a new box. The build in step 7 takes 10 minutes or more.

The steps are in an order that works. The script creates everything in AWS, so the box can be built again the same way; what is made by hand beside it would not be. If the admin needs something the script does not do, [docs/working.md](../docs/working.md) says how to think about it.

## 1. Get ready

Follow [getting-ready.md](getting-ready.md) until the admin has a working AWS profile and an SSH public key.

## 2. Ask the admin

Required:

- **The AWS profile name.**
- **The region**, only if the profile names none.
- **The first admin's username** on the box: lowercase letters, digits and dashes, starting with a letter and not ending with a dash. Usually their own short name.
- **The first admin's SSH public key**: the path of their `.pub` file, usually `~/.ssh/id_ed25519.pub`. If it is anywhere other than `~/.ssh/`, the private half, the same path without `.pub`, is not where SSH looks by itself: add `--ssh-key` with that path to this and every other script, or they cannot sign in to the box.

Optional. Mention each once, with its default, and take the default unless the admin wants otherwise:

| What | Option | Default |
| --- | --- | --- |
| A name for this box. It labels everything, so one account can hold several boxes. | `--deployment` | `team-box` |
| A domain the admin owns, such as `example.com`, to give the box a name on it. See below. | `--domain` | none; the box is reached by its address |
| The size of the data volume that holds every home, in GB. It cannot be grown later by this repo. | `--volume-size` | `50` |
| The addresses allowed to connect by SSH. | `--ssh-range` | `0.0.0.0/0`: anywhere; only people with a key get in |
| A disk quota for each new user: the most disk space their home can use, such as `20G`. | `--default-quota` | none |

If the admin gives a domain, ask whether to create a name on it for the box, and propose the box's name as the subdomain: for the box `team-box` and the domain `example.com`, the name `team-box.example.com`. They may choose another subdomain, or the domain itself. Pass the whole name: `--domain team-box.example.com`.

**Web pages.** If the box gets a name in a domain this AWS account manages, ask one more question, in these words or close to them:

> Should people on this box be able to publish web pages from it?
>
> If yes, the box is open to the internet on the web's two ports, 80 and 443, as well as SSH. Each user gets an address of their own, `https://<their username>.<the box's name>/`, and any user can turn their own web server on and publish there, with no step by you. What they publish comes from your AWS account. Nobody's is on until they turn it on.
>
> If no, the box is open on SSH only, and nobody can publish from it.
>
> This cannot be changed after the box is built. The default is yes.

On a no, add `--no-web`. On a yes, add nothing. A box with no name, or with a name this account does not manage, cannot serve pages: the plan in step 6 says so, and there is nothing to ask.

The size of the machine comes next, in steps 4 and 5.

## 3. Confirm where it will be built

```sh
scripts/check-profile --profile NAME
```

Add `--region NAME` if the profile names none. If a domain was given, add `--dns`: it then also checks that the profile may look up DNS zones and create a record. It does not look at the domain itself; step 6 does.

Show the admin the account number and region it prints (the "Signed in" line is for you; it names the role the profile uses), and have them agree that this is where the box should be built. Do not go on without their agreement.

If it reports missing permissions, stop. Tell the admin what it said: the profile cannot build the box, and they need one with administrator access, or need whoever runs the account to add the listed permissions.

## 4. Choose the machine

This is the first of five questions about size. Give the admin this rule, in these words or close to them:

> Size the machine for the number of people you expect to be working on it at the same time. That is usually fewer than everyone with an account.
>
> We recommend 3 GB of memory and 0.33 cores for each of them for average agentic work. Power users and coders can need much more.
>
> Then add 2 GB reserved for the system, plus 1 GB more at 32 GB, at 64 GB, at 128 GB and at 256 GB. The system needs no cores set aside.
>
> For example, 6 people working at the same time need 18 GB and 2 cores. With the system's reserve that is 21 GB, so a machine with 32 GB.
>
> This will be a guess. Experience will show whether it is sized correctly. If it turns out too large or too small, you can resize it later.

The admin estimates how many of their people are power users or coders, and how much more to allow them. Then tell them what happens when the guess is wrong, in plain words:

> Everyone shares the machine, and nobody has a part reserved. What stops one person from taking it all is a ceiling on each person: the most memory, swap and cores they can have. A person who reaches their memory ceiling has their largest program ended, and nobody else's program is ended. While that program is filling its swap, other people's memory-heavy work can be slower; signing in is not.
>
> If too many people are busy at the same time, the box first gets slower, because idle programs are being moved to swap on disk and brought back. If it goes on, memory runs out, and the box will end the largest running program, whoever it belongs to. The answer to both is a bigger machine.

Why one shared machine, if the admin asks: it is almost always cheaper to make one shared machine bigger than to size a machine so every user has a guaranteed part; machine sizes come in large steps, and when a box moves to the next one, everyone on it gets the whole step; and many people are idle much of the time, so what they are not using is there for whoever is working.

Then ask: **which machine?** The default is `m7g.large`: 8 GB of memory and 2 cores, enough for about two people working at once. Help them find one from their figures in this list. SSH users need memory far more than cores, so the memory-heavy types are often the best fit.

| Machine | Memory | Cores | About, each month |
| --- | --- | --- | --- |
| **General**, 4 GB for each core | | | |
| `m7g.large` | 8 GB | 2 | $60 |
| `m7g.xlarge` | 16 GB | 4 | $119 |
| `m7g.2xlarge` | 32 GB | 8 | $238 |
| `m7g.4xlarge` | 64 GB | 16 | $477 |
| `m7g.8xlarge` | 128 GB | 32 | $953 |
| **Memory-heavy**, 8 GB for each core | | | |
| `r7g.large` | 16 GB | 2 | $78 |
| `r7g.xlarge` | 32 GB | 4 | $156 |
| `r7g.2xlarge` | 64 GB | 8 | $313 |
| `r7g.4xlarge` | 128 GB | 16 | $625 |
| `r7g.8xlarge` | 256 GB | 32 | $1,251 |
| **CPU-heavy**, 2 GB for each core | | | |
| `c7g.xlarge` | 8 GB | 4 | $106 |
| `c7g.2xlarge` | 16 GB | 8 | $212 |
| `c7g.4xlarge` | 32 GB | 16 | $423 |

These are ARM machines, which cost less than Intel for the same work. The Intel ones have an `i` in place of the `g`, such as `m7i.large`, and cost about a fifth more; choose one only when someone needs software that runs on Intel alone. Prices are on-demand in `us-east-1` and differ a little by region. A box cannot move between ARM and Intel later.

The smallest machine the box runs on has 4 GB: on anything smaller, less than 1 GB is left for people after the 2 GB reserved for the system.

## 5. The other four questions

Run setup without `--yes`, with the machine chosen. It creates nothing:

```sh
scripts/setup --profile NAME --admin-user NAME --admin-key ~/.ssh/id_ed25519.pub --instance-type TYPE
```

Under "The figures, with what this machine allows" it prints, for that machine, the range and the recommendation of each figure. Ask the four questions in this order, in these words or close to them, with the figures it printed. The figures below are for the default machine.

> **How much swap?**
>
> Swap is disk space the box uses to hold the memory of programs that are idle, so there is more memory for people who are working. We recommend as much as the machine's memory; disk for swap costs a few cents a GB a month. On this machine you can choose from 1 to 16 GB, and we recommend 8 GB.

> **The most swap one person can have?**
>
> This stops one person's programs from filling the swap, and ends a runaway program of theirs sooner. 1 GB holds what an idle person leaves running, such as an agent waiting for them. You can choose from 1 to 8 GB, and we recommend 1 GB.

> **The most memory one person can have?**
>
> This stops one person's work from taking all the memory. We recommend about a third of the machine, and even less on larger machines. On this machine you can choose from 1 to 5.6 GB, and we recommend 3 GB.

> **The most cores one person can have?**
>
> This stops one person's work from taking all the cores. We recommend about a third of the machine, and even less on larger machines. On this machine you can choose from 0.25 to 2, and we recommend 1.

Tell the admin the recommendations are best guesses, and that each can be changed later on the running box. Take each answer as an option: `--swap GB`, `--user-swap GB`, `--user-memory GB`, `--user-cores N`. Leave an option out when the admin takes the recommendation; that figure then follows the machine if it later moves to another size, while a figure they set stays as set. Swap is whole GB; the others can have decimals, such as `2.5` or `0.5`.

## 6. Show the plan

Run setup without `--yes` again, now with every answer. It creates nothing.

```sh
scripts/setup --profile NAME --admin-user NAME --admin-key ~/.ssh/id_ed25519.pub --instance-type TYPE
```

Add the options the admin chose. Show the admin all of what it prints: what will be created, where, how the machine divides between the system and the people, and the rough monthly cost. Its memory figures are estimated before the build: the machine reports a few percent less than its size, and the box prints the real figures when it is up. A figure outside its range stops it, with the range named; ask the admin again.

The plan says whether the box will serve web pages, and what that opens and creates. Read that part to the admin as it is printed, so the go-ahead covers it.

If a domain was given, the plan says whether the DNS record will be created. If it will not be, tell the admin plainly: this AWS account does not manage that domain, so the box will be reached by its address, and the name works only if they own the domain and have whoever manages it point it at the address. A made-up name cannot work.

Ask for a go-ahead. Build only after the admin gives one.

## 7. Build

Run the same command with `--yes` added.

```sh
scripts/setup --profile NAME --admin-user NAME --admin-key ~/.ssh/id_ed25519.pub --instance-type TYPE --yes
```

It creates everything, waits until the box has set itself up, restarted once and taken its first backup, then signs in and checks it. Let it run; do not interrupt it.

## 8. Report

When it ends with "The box is up", give the admin, exactly as printed:

- **The address**, and the name if there is one.
- **The web address**, when the box serves pages: each user's own pages are at `https://<username>.<the box's name>/` once they turn their server on. Nothing is served until someone does.
- **How to connect**: the `ssh` line. It uses the name only when the DNS record was created; otherwise it uses the address, which always works.
- **The backup password.** It is printed this once. Tell the admin to store it somewhere safe, such as a password manager. It opens the backups without the box. A copy stays in the AWS account, in Secrets Manager, so losing it is not fatal while they can sign in to the account.
- **How the machine divides**, as the box measured it.
- If the plan said no DNS record would be created: the address to point the name at. They create an A record for the name, with that address, wherever the domain is managed. The name works only after they do, and only if the domain is one they really own.

Then have the admin connect once with the `ssh` line to see that it works. The first time, SSH asks whether to trust the box; answering yes is right.

## 9. Add a short name

Ask the admin whether to add a short name for the box to SSH on their computer, so they can connect with `ssh NAME` instead of the address. Recommend the box's name, the deployment name: `team-box` unless another was chosen. They may choose another.

On a yes, add this entry to `~/.ssh/config`, creating the file if there is none, with the short name, the address and the admin's username exactly as setup printed them:

```
Host team-box 203.0.113.10
  HostName 203.0.113.10
  User alex
```

If setup was given `--ssh-key`, add two more lines, with that path:

```
  IdentityFile ~/keys/box_ed25519
  IdentitiesOnly yes
```

Put the entry above any `Host *` or `Match` line, because SSH takes the first value it finds for each setting. If an entry for the same short name or address is already there, show it to the admin and replace it only with their agreement. The address stays on the `Host` line: the scripts connect to the address, so they find the key through the entry too.

Check it: `ssh NAME true` must finish without an error and without asking anything. Then tell the admin they connect with `ssh NAME` from now on.

Suggest [verify.md](verify.md) next: it proves that backup and restore really work. Further users are added with [add-user.md](add-user.md). [status.md](status.md) shows, as people use the box, whether its size and figures are right.

## When setup fails

Every failure prints a "Problem" and a "What to do". Tell the admin both in plain words, and do what it says.

- **Before the build starts**, nothing was created. Fix what it names and run the step again.
- **During the build**, setup removes everything it created and says so. Nothing is left in the account. Fix the cause and start again from step 6.
- **"The box is up" but it could not sign in.** The box is built and stays. The cause is on this computer: the private half of the key is not here, or this computer's address is outside `--ssh-range`. Its message says how to check.

If the cause of a build failure is unclear, run step 7 again with `--keep-failed` added. The failed build then stays, and AWS's own report of what failed is printed. Afterwards remove it with the "destroy everything" level of [teardown.md](teardown.md).

## What setup creates

All of it is tagged `team-box-deployment` with the deployment name, in two CloudFormation stacks:

- `NAME-base`: a small network of its own, a fixed public address, a private S3 bucket for backups, the backup password in Secrets Manager, the role the box uses to reach the bucket, the deployment's settings in Parameter Store, and the DNS record when the account holds the zone. On a box that serves web pages also: ports 80 and 443 open to anyone, a second DNS record for every name under the box's, and one right for the role, to write the DNS record that proves the box's names to Let's Encrypt.

The certificate itself is asked for by the box as it builds. If Let's Encrypt cannot be reached or refuses, the box is still built, and [status.md](status.md) says the front door is not running and what to do.
- `NAME-machine`: the machine, its encrypted data volume and its encrypted swap disk.

The split is what lets the machine be destroyed and rebuilt while the backups and the address stay.
