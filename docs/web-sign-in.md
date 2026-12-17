# Sign-in for web pages

Rules for how a user of the box signs a browser in, how a person's site learns who is visiting, and how a page is kept for the box's users, with their reasons. It is part of a box that serves web pages ([web.md](web.md)) and of no other.

## What it is for

- **A user's pages can be kept for the box's users, with no password to make and pass around.** The box knows who its users are, so it offers sign-in once, for every site, and each user decides which of their pages need it.
- **The front door asks, and the site decides.** Before the front door forwards a request it asks the sign-in service who the visitor is, and tells the site in one header. It forwards the request either way. *Why:* the front door's one rule then knows nothing of what is private, and a user making a page private changes nothing in it.
- **Being a user of the box is proved from SSH.** A user is someone who can sign in to the box over SSH, so that is the proof: the browser shows a code and the user approves it from their SSH session. It is the shape of the OAuth device flow, with the SSH session in the provider's place. No password, no outside service, and the user never handles a key. Presenting an SSH public key in a browser was considered and dropped as too hard for users.
- **Any user of the box can sign in**, with or without a site of their own. A person with no account cannot; a user's own nginx may set a password for them.

## The sign-in service

- **One system service, `team-box-signin.service`, run as an account of its own, `team-box-signin`, that owns nothing but what the service keeps.** It is `box/web/signin.py`: Python's standard library and nothing else. *Why Python:* the box's own programs are already written in it, and it brings in no package.
- **It is the one program of the box that answers requests from the internet, so it is small and closed in.** It has no network of its own, no way into a home, nothing it can write but its own folder, and no right it could gain: the unit says each. Do not give it `PrivateUsers=`: it must see the box's real user numbers.
- **It listens on no network address. systemd makes its two sockets and hands them over**, so they are there before the service is, owned as they must be, and a request that arrives while the service restarts waits and is not refused.
  - `/run/team-box-signin/front.sock`, for the front door: group `www-data`, which the front door's workers run as, and closed to everyone else. It speaks HTTP and reads no request body; the front door sends none.
  - `/run/team-box-signin/user.sock`, for a user's command: open to everyone on the box. One line of JSON in, one out.
- **What it accepts**, and nothing else: from the front door, "who is this visitor" before each request, the two addresses the front door keeps on every site, and the pages of the box's own name; from a user, to look at or approve a code, to make a link, and to list or end their own sign-ins; from root, to list and end anyone's, and to count them.
- **Who is asking on the users' socket is never read from the message.** It is the user number the kernel gives for whoever connected (`SO_PEERCRED`), fixed when they connected. Sending other credentials is refused by the kernel, and a user namespace or a setuid program changes nothing. So the approve command needs no secret, and one user cannot approve as another.
- **It keeps the sign-ins in `/var/lib/team-box-signin`, on the root disk, readable by itself and root.** For each: the user, when it was approved and last used, the browser and address that asked, and a hash of each cookie, never the cookie. Codes, links and the step that gives a site its cookie are short-lived and kept in memory alone, so nothing a visitor can ask for is written to disk.
- **None of it is backed up.** After a restore of the box the service starts with nobody signed in, and everyone signs in again. *Why:* a sign-in is cheap to make again, and a backup of them would be one more thing to keep secret.
- **Making codes from the internet is limited**: ten waiting at once for one address, and 2,000 in all. Past that the page says to wait.
- **A box that serves no web pages has none of it**: no account, no unit, no socket. `team-box-web approve`, `login` and `sessions` say so.

## Signing in

There are two ways, both the same mechanism.

- **From the browser.** A visitor who needs to sign in is sent to the sign-in page, which is the box's own name, `https://<box-name>/`. It shows a code and the one line to run on the box, `team-box-web approve <code>`. The user runs it in their SSH session or gives it to their agent. The page then goes on by itself, signed in, to where the visitor was going. It asks every two seconds, and again the moment the tab is looked at, since a phone stops a tab left behind; with scripts off it reloads itself.
- **The approve command says what it is about to approve**: the browser, the address it asked from, when, and whose page it wants. It asks for a yes on a terminal. With no terminal, as when an agent runs it, it approves nothing and says to run it again with `--yes`, which the skill tells an agent to do only after reading the same lines back to the user. *Why:* a code signs in the browser it was shown to, as whoever approves it, so a code someone else sent signs that person in as the user. The lines are how a user tells their own browser from a stranger's.
- **From the box.** `team-box-web login` prints a link that works once, within 5 minutes, and a QR code of it for a phone, drawn by `qrencode`. **Opening the link shows a page with one button, and the button signs in.** *Why a button:* chat programs and some QR readers fetch a link to show a preview, which would spend it before the person opens it.
- **A code lasts 10 minutes and works once.**
- **Knowing a code is not enough to take the sign-in.** It goes to the browser that was shown it, which holds a cookie made with the code, and to no other.
- **Where the visitor was going is kept with the code, in the service**, and never in the page. After signing in a visitor is sent only to a path on a site under the box's own name.

## How long it lasts, and ending it

- **A sign-in ends after 30 days without use, and after 90 days whatever its use.**
- **Ending a sign-in takes effect at the browser's next request, on every site**, because the service is asked each time.
- **A connection already open is not asked about again.** A WebSocket is one request, so it stays open until it closes. This is accepted.
- **A user ends their own**: `team-box-web sessions` lists their signed-in browsers, each with when it was approved, when it was last used, what browser it is and from where; `team-box-web sessions end <id>` ends one, and `end --all` every one. The sign-in page shows a signed-in user the same list, with a button for each.
- **An admin ends anyone's**: the same command as root, with `--user`. `sessions` is the one thing `team-box-web` does as root.
- **Locking a user ends every browser signed in as them, at once, and a locked user can approve no code.** The service reads the list of locked users, `/etc/team-box/locked`, which everyone may read, at each request; and `team-box-lock-user` also tells the service to drop what it holds of them, so nothing of an earlier sign-in is there when they are invited again. Removing a user does the same.
- **Signing out and ending a sign-in from the browser are refused unless the request comes from the sign-in page itself.** *Why:* every user's site is the same site as the sign-in page to a browser, so a page on one could otherwise send the request for a visitor.

## The cookies, and why each site has its own

- **The main sign-in is a cookie for the box's own name only**, never for the names under it.
- **Each site gets a cookie of its own**, the first time that site sends the visitor to sign in. It works for that site and no other. *Why not one cookie for every name:* each site belongs to a different user, and one cookie sent to all of them would let one user's site collect it and visit another's as the visitor.
- **Every cookie is HTTPS-only, unreadable by scripts, and named with the `__Host-` prefix**, so a page on one user's site cannot set or replace it for another site or for the box's name. A site can replace its own, which only signs the visitor out of that site.
- **The sign-in cookies never reach a user's server.** The front door removes every cookie whose name starts with `__Host-team-box` from a request before it forwards it. A browser holds one for a site; the front door removes two and drops the whole `Cookie` header if one is still there.
- **A site learns a visitor's name only after it has sent them to sign in.** A signed-in visitor reading one user's public pages is not named to that user.
- **A site's cookie lasts 12 hours, and is renewed with nothing for the visitor to do.**
  - While it is in use: when the service is asked about a request whose cookie is past half its life, and the sign-in it came from is still good, it gives the front door a new one, and the front door adds it to the answer. *Why on the answer:* a script's request cannot be sent round through the box's name and back, so a page left open would otherwise lose its background requests each time the cookie ran out.
  - After it has run out: a browser opening a page or sending a form is sent round through the box's name and back with a new one. Every step answers 307, which keeps a form whole.
- **A page left open and untouched for more than 12 hours gets one "not signed in" for a background request**, and a WebSocket it opens is refused, until a click or a reload. This is accepted. *Why 12 hours and not fewer:* ending a sign-in takes effect at once whatever the cookie's life, so a longer life costs nothing and makes this rare.
- **One limit is known.** A page on a user's site can set many large cookies for the box's name without the prefix, and a browser then sends them to the sign-in page, which refuses a request that large. A user can so break sign-in for the visitors of their own pages until those clear their cookies.

## The front door

- **Before forwarding a request to a person's site, the front door asks the service who the visitor is**, with nginx's `auth_request`. The question is always a GET with no body, whatever the request is, so an upload is not sent twice.
- **It costs about a quarter of a millisecond a request.** *The front door keeps its connections to the service open* (`keepalive`): a new one for each request cost six times as much when measured.
- **It tells the site in one header, `X-Team-Box-User`, holding the username. For a visitor who is not signed in there is no header at all**, since nginx sends none whose value is empty. The front door always sets it, so a value a visitor sends is thrown away. Only the front door can reach a person's socket, so a site can trust it.
- **It keeps the addresses under `/_team-box/` for itself on every site**, never forwarded: `login`, where a site sends a visitor to sign in, and `accept`, where the site is given its cookie. The address it asks the service on is there too, and closed to visitors. A request's body is thrown away at these addresses, so a form passing through reaches nobody.
- **The box's own name is the sign-in page**, in a server of its own. A name two levels down and the bare address still answer "not found".
- **If the service is down or does not answer within two seconds, the front door treats the visitor as not signed in.** Public pages keep working; private ones ask for a sign-in that cannot finish, and the sign-in page says it is not working.
- **The front door ignores `X-Accel-Redirect` from a person's server.** *Why:* nginx would otherwise let a person's server send the front door to one of its own inner addresses in place of an answer.

## What a user does

- **`~/www/private/` is served only to signed-in users of the box**, with no configuration: the first `team-box-web enable` makes the folder and writes the lines. Everything else in `~/www` is open to the world.
- **Anything else is two lines in the user's own nginx**, the same two the private folder has: one sends a browser that is not signed in to sign in, and one answers a script "not signed in" with a 401 and no redirect. A script is told from a page by `Sec-Fetch-Mode`, which every current browser sends; a client that sends none is treated as a page.
- **The configuration `enable` writes has `absolute_redirect off`.** *Why:* a person's nginx listens on a socket and would write its redirects with `http://` in front. Port 80 answers that with a 301, which turns a form being sent into a plain request and loses it.
- **An app behind the user's nginx receives the header** and can use it as its sign-in. It must listen on its socket in the user's runtime folder and nowhere else, or the header could come from anyone on the box.
- The skill `team-box-web` has each of these as lines to copy: another folder, a whole site, an app, only named users, and a password for a person with no account.

## Status and verify

- **Status says whether the sign-in service answers, and how many browsers each user has signed in.** It does not count as overdue.
- **Verify proves it** with two test users: a page one keeps in `~/www/private/` is refused to a visitor; the other approves the code and the page is served; that sign-in is ended and the page is refused again. After a rebuild it finds the service running with nobody signed in.

Not built: see [not-built.md](not-built.md).
