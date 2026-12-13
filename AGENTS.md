# team-box

A repo an agent follows to stand up, operate and restore a multi-user Linux box on AWS, with point-in-time backup of every home. Other AWS setups, and anything about what people do on the box, do not belong in it.

This is a starting point; the procedures, scripts and templates are not written yet.

## Rules

- This repo is public. Nothing sensitive or personal goes in it: no account ids, profile names, real domains, addresses, usernames, keys, passwords or machine names, in files, examples, tests or commit messages. Examples use made-up names.
- The repo holds no state. Nothing about a deployment is written into the checkout; what a deployment needs lives in the AWS account.
- Before every push, check the whole history to be pushed for sensitive content. A finding stops the push until the history is clean.
