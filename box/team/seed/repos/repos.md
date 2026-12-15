# Repositories

`repos/` holds the team's source repositories. Each is a bare git repository, `repos/<name>.git`, and it is the team's copy: what is pushed here is what the team has.

Nobody works in this folder. Each person clones a repository into their own home and pushes back here.

## Using one

- Clone it into your home: `git clone /srv/team/repos/<name>.git ~/code/<name>`.
- Work, build and test in that clone. Push when the work is ready to hand on.
- To list the repositories: `ls /srv/team/repos`.

## Adding one

- A new repository: `git init --bare --shared=group -b main /srv/team/repos/<name>.git`. Name it in kebab-case.
- One that lives somewhere else, such as GitHub: `git clone --bare <address> /srv/team/repos/<name>.git`, then `git -C /srv/team/repos/<name>.git config core.sharedRepository group` and `chmod -R g+rwX /srv/team/repos/<name>.git`.
- Always create it shared with the group, as above. Without that, another person's push can leave files the rest of the team cannot write.

## Trust

Git refuses a repository owned by another user unless it is listed as safe. This computer lists `/srv/team/repos/*` for everyone, in `/etc/gitconfig`. If git says "dubious ownership" for a repository here, that entry is missing: tell the person.
