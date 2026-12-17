# The repo

Rules for this repo, with their reasons, and how to change it.

- **The repo is public, and nothing sensitive or personal goes in it**: no account ids, profile names, real domains, addresses, usernames, keys, passwords or machine names, in files, examples, tests or commit messages. Examples use made-up names. *Why:* an admin must be able to clone it with no account or invitation, so everyone can read all of it, history included.
- **Before every push, the whole history to be pushed is checked for sensitive content**, with `tools/check-push`. A finding stops the push until the history is clean. *Why:* a pushed commit cannot be taken back.
- **The repo holds no state.** Nothing about a deployment is written into the checkout beyond how to reach it (the next rule). *Why:* a fresh clone and an AWS profile must be enough to operate or restore any deployment, by anyone with access to the account.
- **The checkout remembers how to reach one deployment, and nothing about it.** Once a script finds a deployment, it writes the profile, region and deployment name to `.team-box.local`, which git ignores; later scripts use them for options left out, and options given win. Destroying everything of that deployment removes the file. *Why:* a later session should not have to ask again for what it needs to reach the account. Those three are enough: everything else is read from the account, and an SSH key kept outside `~/.ssh/` belongs in the admin's own `~/.ssh/config`.
- **Scripts and templates are the easy path for every job, and the only thing a rebuild runs.** An agent is free to change them, or to work another way, to fit a team. *Why they are worth keeping current:* a box is rebuilt from the repo and the account alone, for an admin who cannot check the result themselves, and what was done by hand is in neither.
- **Every failure says in plain words what to do next.** Scripts stop through `die` with a problem and a next step. *Why:* the admin may be only minimally technical, and neither message alone is enough for them.
- **AWS resources are created with CloudFormation, and scripts are bash with the AWS CLI.** *Why:* CloudFormation keeps its state in the account, not the checkout, and bash with the CLI needs nothing else installed. The scripts stay within what macOS's old bash can run.
- **Everything is tagged `team-box-deployment=<name>` and named after the deployment.** *Why:* one account can hold several boxes, and teardown can prove nothing of one is left.
- **The AWS profile is used only on the admin's computer.** It is never copied to the box.

## Changing this repo

- Check scripts with `shellcheck -x` and templates with `cfn-lint`.
- After changing a step of the build or their order, run `bash box/provision check`. It reads the plan, [box/steps/README.md](../box/steps/README.md), and says what is wrong with it. The build makes the same check before its first step.
- A step sets up one thing and is named for it, with no number in the name: the order is the plan's alone. It opens with a comment saying what it sets up. A new decision about the box gets a step of its own.
- Test against a real AWS account, under a deployment name of your own, and destroy everything afterwards, failed runs included. `scripts/verify` is the test of a box.
- A test box that serves web pages is set up with `--test-certificate`: its certificate then comes from Let's Encrypt's staging service, which browsers refuse and which has no weekly limit worth the name. The real service gives a few certificates a week for one set of names, and a box built and destroyed over and over under one name runs into that. Use a real certificate only when the certificate is what is being tested. `scripts/verify` fetches from such a box without checking the certificate against the authorities, and says so.
- The join block has not yet been followed end to end by a user's agent. `scripts/verify` enrols a key by password from Linux, but the block's own macOS and Linux steps are untested as written, and its Windows PowerShell commands have not been run on Windows. Test each when a machine is at hand, and say here once it has been.
- Run `tools/check-push` before every push. It takes a private file of words that must never appear, such as your test account's id; keep that file outside the repo.
