# Web pages

Rules for the web server each person can run and the front door that reaches it, with their reasons.

## A name for each person

- **Each person's pages are at `https://<username>.<box-name>/`**, a name of their own under the box's. *Why a name and not a path under the box's one name:* browsers keep sites apart by name and never by path. Under paths, every person's pages would be one site: one person's script could read another's cookies and stored data, and act as a visitor signed in to another person's app, and nothing a server does to requests stops it. Paths were worked through first and dropped for this.
- **A username is also a name on the web, so it cannot end with a dash.** A lowercase letter, then lowercase letters, digits and dashes, fits a web name on every point but that one. add-user and setup refuse such a name. Do not loosen the rule for usernames: every character it allows is one the web allows. A user from before the rule keeps their account, and `team-box-web enable` tells them why they cannot have a site.
- **One DNS record, `*.<box-name>`, covers every person**, beside the record the box has. No record is made for a user. Setup creates it only on a box that serves pages.

## Whether a box serves pages

- **A box serves web pages unless the admin says no at setup.** Setup says plainly what yes means: ports 80 and 443 are open to the internet, and any user who turns their server on publishes there, from the admin's AWS account, with no step by an admin.
- **A box that does not has nothing of it**: no nginx installed, nothing listening, ports 80 and 443 closed, no wildcard record and no DNS right in its role. `team-box-web` is there and says so.
- **A box serves pages only when it has a name in a zone the account holds.** With no name, or a name managed elsewhere, setup says the box will serve none. *Why:* every address is a name under the box's, and the certificate is proved through that zone.
- **It cannot be changed after setup**, like everything else the repo does not update on a running box.

## The certificate

- **One certificate, from Let's Encrypt, for the box's name and every name under it.** It is set up once for the box and never touched for a user.
- **It is proved through DNS**, which a certificate for every name under another requires. certbot and its Route 53 plugin, both from Debian, do it with the box's role: the role may write one record, the TXT record `_acme-challenge.<box-name>`, in the one zone, and no other name, type or zone. Two more rights come with it that AWS cannot narrow: to wait for a change to take effect, and to list the zones of the account, which the plugin uses to find the zone. **So root on the box can see the names of every zone in the account**, and nothing in them.
- **No email address is given to Let's Encrypt.** *Why:* the account is the box's and no person's, and status shows the certificate's last day.
- **It renews by itself**: certbot's own timer, from Debian's package, runs twice a day and renews a certificate within 30 days of its end. After a renewal the front reads the new one, by a hook in `/etc/letsencrypt/renewal-hooks/deploy/`.
- **The certificate, its key and the Let's Encrypt account are in the hourly system backup**, beside the SSH host keys, copied whole: the folder is links and modes as much as files. A restore of the box puts them back before the front starts, so a rebuild under the same name asks for no new certificate. *Why:* Let's Encrypt limits how many it gives for one name in a week.
- **A certificate that cannot be had does not fail the build.** `team-box-front` gets the certificate and starts the front; the build runs it, trying three times, a timer runs it again every hour, and it changes nothing that is already right. Until it works, status says the front is not running. *Why:* an outage at Let's Encrypt, or its weekly limit, should not cost a box.

## The front door

- **One nginx, from Debian, is the only thing listening on ports 80 and 443.** Port 443 is open to anyone; port 80 only redirects to it.
- **One fixed rule forwards a request to the person named in its address**, over a Unix socket whose path holds that name. Adding a user, or a user turning their server on or off, changes nothing in the front and needs no reload. The rule admits only what a username may be, so a name can never point outside its own folder.
- **The request goes on with its headers and path as they came, but for what the front sets.** It adds the visitor's address (`X-Forwarded-For`) and that the request came over HTTPS (`X-Forwarded-Proto`). It sets the address fresh and never adds to a list: the front is the edge, and a visitor could send a list of their own. It also says who the visitor is, when they are signed in, and removes the sign-in cookies: [web-sign-in.md](web-sign-in.md).
- **Before it forwards a request, the front asks the box's sign-in service who the visitor is**, and forwards it either way. It keeps the addresses under `/_team-box/` on every site for itself. Both are in [web-sign-in.md](web-sign-in.md).
- **WebSockets and other long-lived connections pass through, and may be silent for an hour** before the front closes them; nginx's own default is a minute. *Why an hour:* the front should not be what cuts a quiet connection, and an app that says something once an hour is easy to write; the cost is one held connection. A person's own server may close sooner.
- **The front sets no limit on the size of a request.** nginx's default would refuse an upload over 1 MB. Each person's configuration sets theirs.
- **A person whose server is off, a locked person and a name that is no user all give the same "not found".** The front turns its own "bad gateway" into it. An answer a person's own server sends passes through as it is, a 502 of its own included. A name two levels down and the bare address give "not found" too.
- **The box's own name is the sign-in page** ([web-sign-in.md](web-sign-in.md)).
- **The front ignores `X-Accel-Redirect` from a person's server**, which nginx would otherwise follow to an address of the front's own.
- **Each request to a name with no server behind it leaves a line in the front's error log**, besides the line every request leaves in its access log. They are left as they are. *Why:* nginx cannot look for a socket before it tries one, quietening them would also hide a server that is failing, and Debian's daily rotation, which keeps two weeks, bounds both logs alike.
- **The front's logs are root's.** A person has their own server's logs.
- **Debian's nginx package starts nginx with a default site the moment it is installed.** The build tells the package to start nothing, removes that site, and starts nginx only once the front's own configuration and the certificate are there.

## Each person's server

- **Each person can run one nginx of their own, and nobody has one until they turn it on**, with `team-box-web enable`, no root and no admin. *Why their own server, and not the front serving folders out of homes:* homes stay closed, since the person's nginx reads the person's own files and the front is given no right into any home; the processes are the person's, in their slice and under their ceilings; the configuration and the pages are in the home, so the snapshots, the backups and a restore of the home cover them with nothing new; and it is the per-person database over again, a unit installed for everyone and on for nobody.
- **It is run by the person's own systemd**, from one unit installed for everyone, `team-box-nginx.service`. Whether it starts at boot is a link in the home. Since every person lingers ([sharing.md](sharing.md)), it starts when the box does and keeps running after its owner signs out.
- **Everything it writes is in the home, but for two files**: the configuration in `~/.config/team-box/nginx/nginx.conf`, the pages in `~/www`, the logs and working files in `~/.local/state/team-box/nginx`. The two are its socket and its pid file.
- **The pid file is in the person's runtime folder, `/run/user/<number>`**, set where the unit starts the server. *Why:* in the home, a home put back from a snapshot or a backup would carry a pid file naming a program long gone, as a database's did.
- **The socket is in `/run/team-box-web/<username>/`**, a folder the person owns, whose group is the one the front's workers run as, closed to everyone else (`0750`). The person's runtime folder would not do, since the front cannot enter it. nginx makes its socket open to all, so the folder is the only gate: only the person can put a socket there, the front can reach it, and no other person can. *Why in `/run`:* no socket outlives a restart. The cost is that the folders must be made at every boot: add-user, and a restore of the box, write one line for each user in `/etc/tmpfiles.d/team-box-web.conf`, and systemd makes the folders from it before anyone's server starts.
- **The unit removes a socket left behind before it starts the server.** *Why:* nginx killed outright leaves its socket, and the next one cannot start while it is there.
- **It starts small**: one worker process, about 10 MB of memory when idle.
- **The first `enable` writes a configuration that serves the files in `~/www`**, and makes that folder with one page in it when neither is there, and `~/www/private` in it, which is served only to signed-in users of the box ([web-sign-in.md](web-sign-in.md)). The configuration is the person's to change: nginx reads full paths only, so `enable` writes them out. `team-box-web reload` checks it and applies it, and a configuration with a mistake is refused with nginx's own words while the running server keeps the one it had.
- **Its logs are started anew every week, and the week before is kept**, by a timer of the person's own that `enable` turns on with the server. *Why:* a server open to the internet is visited by programs all day, and a log that only grows would fill its owner's quota.
- **The command does not manage apps.** The default configuration carries one commented example of an app under a path, and the user skill, `team-box-web`, says exactly how one is set up.

## More than one app

- **A person may run several apps as paths under their one name**, `/blog/` and `/shop/`, each a program of theirs that their own nginx forwards to. Nothing is built at the front for it.
- **A program listens on a Unix socket in the person's runtime folder, never on a local port.** *Why:* any user on the box can connect to a local port, going around the front and the person's nginx, and two people can pick the same port.
- **Each app's cookies are kept to its own path, and marked unreadable by scripts and HTTPS-only**, by two lines in the person's nginx as it forwards (`proxy_cookie_path`, `proxy_cookie_flags`). *Why:* many apps set their cookie for `/`, and two with the same cookie name would overwrite each other.
- **One person's apps are one site to a browser**: a script on a page of one can call another as the signed-in visitor. This is accepted: the apps are the same person's, with nobody hostile on the other side. Keeping cookies from scripts lowers the risk and does not remove it.
- **A page on one person's site can set a cookie for the box's own name, which a browser then sends to every person's site.** A cookie that matters is named with the `__Host-` prefix, which browsers keep to the one site that set it. The front does not enforce this, since enforcing it would break ordinary apps. The skill says so.
- **An app may have systemd hold its socket**, so a restart refuses no request and the program need not run until the first one. It asks three things of the app: to take a socket handed to it, to finish requests in progress when told to stop, and to tell systemd when it is ready. The skill gives it as a second example; a plain service is the default.

## Locking, restoring and status

- **A locked user's site stops**, with everything else they run ([access.md](access.md)), and their name gives "not found".
- **Restoring a home stops the person's services before the home is swapped and starts them after**, the web server among them ([database.md](database.md)).
- **A restored box serves every site that was on**, with no step by anyone: the folders for the sockets are made again, and lingering starts each server.
- **Status says whether the box serves pages, whether the front is running, the certificate's last day, whether the sign-in service answers and how many browsers each user has signed in, and who has a server and whether it runs.** None of it counts as overdue.

Not built: see [not-built.md](not-built.md).
