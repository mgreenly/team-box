---
name: team-box-web
description: Put pages or an app on the web from my home on this shared computer, at my own address, open to the world or only to this computer's users. Use when the user wants to publish a page, a site, a folder of files, an app, an API, a webhook or a dashboard on the internet from this computer, asks what their web address is, wants their own web server turned on or off, wants a program of theirs reachable from a browser or a phone, wants a second app beside the first, wants to change their nginx configuration or read their web server's logs, or asks why their address says "not found", "bad gateway" or "forbidden". Also when they want a page, a folder or an app kept private, for signed-in users or for named people only; when a browser shows them a code to sign in, or they give you a line starting "team-box-web approve"; when they want to sign in on a phone; when an app should know who is visiting; or when they want to see or end their signed-in browsers.
---

# My own web server on this computer

Each person on this computer can have a web server of their own, reached from anywhere at an address of their own:

```
https://<username>.<this computer's name>/
```

**Nobody has one until they turn it on**, and turning it on needs no admin. It is nginx, run by the user's own systemd, with its configuration and pages in their home. This computer's front door receives every request, over HTTPS, and passes each to the server of the person named in the address.

Everything below runs as the user, with no `sudo`. If a step seems to need `sudo`, stop: see the last section.

Start here. It says the address, and whether the server is set up and running:

```sh
team-box-web status
```

If it says this computer serves no web pages, nothing here can be done: it is decided when the computer is set up. Tell the user to ask the admin.

## Turn it on

```sh
team-box-web enable
```

The first time, this writes the configuration and makes `~/www` with one page in it. Every time, it starts the server and sets it to start whenever this computer does. It prints the address. The server keeps running after the user signs out.

Before turning it on for someone who has none, say what it means: what they put in `~/www` can be read by anyone on the internet who has the address, except what is in `~/www/private`, which only this computer's users can open ("Pages for this computer's users only", below). Then do it; it is their decision and nobody else's.

## Turn it off

```sh
team-box-web disable
```

This stops the server and stops it starting at boot. The pages and the configuration are kept, and `team-box-web enable` brings it back as it was. While it is off, the address answers "not found".

## Publish pages

A file in `~/www` is served as it is, with no configuration and no reload:

| File | Address |
| --- | --- |
| `~/www/index.html` | `https://alex.example.com/` |
| `~/www/notes.html` | `https://alex.example.com/notes.html` |
| `~/www/docs/index.html` | `https://alex.example.com/docs/` |
| `~/www/docs/plan.pdf` | `https://alex.example.com/docs/plan.pdf` |

**Everything in `~/www` is public as a file, except the folder `~/www/private`.** Put there only what a browser needs: pages, images, scripts and styles. Never an app's code, its data, a `.env` file, a `.git` folder or a password, in `~/www/private` either. *Why:* the server hands over any file in that folder to whoever asks for it by name, and what is in `~/www/private` to every user of this computer.

Check a page from this computer the way a visitor gets it:

```sh
curl -sI https://alex.example.com/notes.html
```

When `team-box-web status` says the certificate is a test one, add `-k` to every `curl` here, or it prints nothing: such a computer was set up for testing, and neither curl nor a browser trusts its certificate.

## Change the configuration

The configuration is `~/.config/team-box/nginx/nginx.conf`, the user's to change. After every change:

```sh
team-box-web reload
```

It checks the file first. When the file has a mistake it says which line, changes nothing, and the server goes on with the configuration it had. Fix the line and run it again. *Why reload and never `disable` then `enable`:* a reload drops no request, and a stop makes the address answer "not found" until the start.

Four rules for that file:

- **Leave the `listen unix:/run/team-box-web/...` line as it is.** *Why:* it is the one place the front door looks for this user.
- **Leave the `absolute_redirect off;` line as it is.** *Why:* without it nginx writes its redirects with `http://` in front, and a form a visitor was sending is lost on the way round.
- **Write every path out in full**, `/home/alex/www`, never `~/www` or `$HOME/www`. *Why:* nginx does not understand either.
- **Do not add a `listen` with a port.** *Why:* the front door never looks at a port, so it would serve nobody outside, and any other user of this computer could connect to it.

The largest upload a visitor may send is the `client_max_body_size` line, `50m` to begin with.

## Logs, and what an answer means

```sh
tail -n 50 ~/.local/state/team-box/nginx/access.log    # one line for each request, with the visitor's address
tail -n 50 ~/.local/state/team-box/nginx/error.log     # what went wrong
journalctl --user -u team-box-nginx -n 30              # why the server did not start
```

The logs are started anew every week, and last week's are beside them with `.1` after the name.

- **"404 Not Found" at every address, even `/`:** the server is not running. `team-box-web status`, then `team-box-web enable`.
- **"404 Not Found" at one address:** there is no such file in `~/www`, or no `location` for that path.
- **"403 Forbidden":** the address is a folder with no `index.html` in it.
- **"502 Bad Gateway":** nginx is running and the app behind that path is not, or listens somewhere else. See "Run an app": `systemctl --user status shop`, and compare the socket in the unit with the one in the configuration.
- **"413 Request Entity Too Large":** an upload is over `client_max_body_size`.
- **A browser warning about the certificate:** not something the user can fix; tell them to ask the admin.

## Run an app

An app is a program of the user's that answers requests, such as a site with sign-in, an API or a dashboard. When the program runs in a container, read this section, then "A container on the web" in the `team-box-containers` skill, which has the one way a container is reached. It gets a path under the user's one address: `https://alex.example.com/shop/`. The user's nginx passes requests for that path to the program. There are five steps, and each has one way this computer expects it done.

The examples use an app named `shop`, a user named `alex` whose number is `1001`, and the address `alex.example.com`. Use the app's own name, and get the real values with:

```sh
id -un                    # the username
id -u                     # the number
echo $XDG_RUNTIME_DIR     # the runtime folder, /run/user/<number>
team-box-web status       # the address
```

### 1. Where things go

| What | Where | Why |
| --- | --- | --- |
| The program and its code, data and secrets | anywhere in the home **outside** `~/www`, such as `~/projects/shop` | everything in `~/www` is public |
| What the browser loads: images, scripts, styles, built pages | `~/www/shop/` | nginx serves it without waking the program |
| The address | `/shop/` | one path for each app |

### 2. The program listens on a socket, never on a port

The program listens on a Unix socket in the user's runtime folder: `/run/user/1001/shop.sock`. **Never on a local port** such as `localhost:8000`. *Why:* any user of this computer can connect to a local port, going around the front door and around the user's nginx, and two users can pick the same port. The runtime folder can be opened by its owner alone.

How common servers are told to:

| Server | How |
| --- | --- |
| gunicorn | `--bind unix:/run/user/1001/shop.sock` |
| uvicorn | `--uds /run/user/1001/shop.sock` |
| Node | `server.listen('/run/user/1001/shop.sock')`, after removing a file left there by the last run |
| Go | `net.Listen("unix", "/run/user/1001/shop.sock")`, after removing a file left there by the last run |
| Python's own `http.server` | a `socketserver.UnixStreamServer` given the path and a handler that is a `BaseHTTPRequestHandler`, after removing a file left there by the last run; override the handler's `address_string` to return a fixed word, since a socket has no visitor address |

In a systemd unit the runtime folder is written `%t`, so the same unit works for any user: `%t/shop.sock`.

### 3. Run the program as a service

Write `~/.config/systemd/user/shop.service`:

```ini
[Unit]
Description=shop

[Service]
WorkingDirectory=%h/projects/shop
ExecStart=/usr/bin/python3 %h/projects/shop/app.py %t/shop.sock
Restart=on-failure

[Install]
WantedBy=default.target
```

`%h` is the home and `%t` the runtime folder. `ExecStart` is the command that starts the program, with the full path of the program it runs. Then:

```sh
systemctl --user daemon-reload
systemctl --user enable --now shop
systemctl --user status shop          # is it running
journalctl --user -u shop -n 50       # what it printed
ls -l $XDG_RUNTIME_DIR/shop.sock      # the socket is there, a second after the start
```

It starts when this computer does, keeps running after the user signs out, and is started again if it crashes. After changing the unit file, run `systemctl --user daemon-reload` and `systemctl --user restart shop`. *Why a service and not a program left running in a terminal:* that one is gone at the next restart of the computer.

Try the program by itself before nginx is involved:

```sh
curl --unix-socket $XDG_RUNTIME_DIR/shop.sock http://localhost/shop/
```

### 4. Tell nginx about it

Add one of these two shapes inside the `server { }` block of `~/.config/team-box/nginx/nginx.conf`, then run `team-box-web reload`. The file already holds the first, as lines that start with `#`.

**Shape one: the folder first, then the program.** A request under `/shop/` is answered from `~/www/shop/` when a file is there, and passed to the program when not. It fits every kind of app, a ready-made one and one that makes its pages on the server included. Use it unless the second fits. Keep `~/www/shop/index.html` out of the folder when the program makes the first page itself, or the file is served in its place.

```nginx
location /shop/ {
  try_files $uri $uri/index.html @shop;
}
location @shop {
  proxy_pass http://unix:/run/user/1001/shop.sock;
  proxy_http_version 1.1;
  proxy_set_header Host $host;
  proxy_set_header X-Forwarded-For $remote_addr;
  proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
  proxy_set_header Upgrade $http_upgrade;
  proxy_set_header Connection $connection_upgrade;
  proxy_read_timeout 1h;
  proxy_cookie_path / /shop/;
  proxy_cookie_flags ~ httponly secure;
}
```

**Shape two: a fixed path for the program.** Only `/blog/api/` is passed to the program. Any other address under `/blog/` that is not a file gets the app's main page, `~/www/blog/index.html`. It is the better shape for an app the user writes themselves, with its pages built into `~/www/blog/` and its program answering only under `/api/`: the session cookie is kept to the API's path, and a link deep into an app that does its own routing in the browser still works.

```nginx
location /blog/api/ {
  proxy_pass http://unix:/run/user/1001/blog.sock;
  proxy_http_version 1.1;
  proxy_set_header Host $host;
  proxy_set_header X-Forwarded-For $remote_addr;
  proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
  proxy_set_header Upgrade $http_upgrade;
  proxy_set_header Connection $connection_upgrade;
  proxy_read_timeout 1h;
  proxy_cookie_path / /blog/api/;
  proxy_cookie_flags ~ httponly secure;
}
location /blog/ {
  try_files $uri $uri/ /blog/index.html;
}
```

In both, the socket is written with the real number, `/run/user/1001/...`: nginx does not understand `%t` or `$XDG_RUNTIME_DIR`.

What the lines are for, so none is dropped:

- `proxy_pass` has nothing after the socket. The program then receives the address as the visitor typed it, `/shop/cart` or `/blog/api/posts`, with the app's path still in front.
- The three `proxy_set_header` lines tell the program the name it was reached by, the visitor's address, and that the visitor came over HTTPS. Without them a program logs the wrong address and may write links that start with `http://`.
- `Upgrade` and `Connection` let a WebSocket through. `proxy_read_timeout 1h` lets a connection stay quiet for an hour; without it nginx closes one after a minute of silence.
- **`proxy_cookie_path / /shop/;` keeps the app's cookies to the app's own path.** *Why:* most apps set their sign-in cookie for the whole site, `/`. Two apps of the user's that both do, under the same cookie name, would overwrite each other's, and a visitor signed in to one would be signed out of the other. The second part of the line is always the path of the `location` that passes to the program: `/shop/` in shape one, `/blog/api/` in shape two.
- **`proxy_cookie_flags ~ httponly secure;` marks every cookie unreadable by scripts and HTTPS-only.** *Why:* a script on a page can then not read a sign-in cookie, and it is never sent over plain HTTP.

### 5. Tell the app its path

The app must know it sits under `/shop/` and not at `/`, so that the links, redirects and addresses of scripts and styles it writes begin with `/shop/`. Every framework has a setting for it, under names such as base path, root path, base URL, public path or `SCRIPT_NAME`. Find the app's and set it to `/shop`. A program the user writes themselves answers under that path directly. *How to tell it is wrong:* the first page loads and its styles or links do not, and their addresses in the page begin with `/` followed by something other than `shop`.

Then check from outside, as a visitor:

```sh
curl -si https://alex.example.com/shop/ | head -n 20
```

### A second app

The same five steps under another name and another path: `~/projects/blog`, `~/www/blog/`, `%t/blog.sock`, `blog.service`, and its own `location` blocks. Each app has its own socket and its own unit.

### Optional: restarts that refuse no request

With the plain service above, a request that arrives while the program restarts gets "502 Bad Gateway". For an app that supports it, systemd can hold the socket itself and hand it to the program. A request that arrives during a restart then waits and is answered by the new program, and the program need not run until the first request. The plain service stays the default; use this when a dropped request matters.

It asks three things of the app. Check the app's or its server's documentation for each, and do not use this if one is missing:

1. **It takes a socket handed to it** and does not open its own. systemd passes it as file descriptor 3 and sets `LISTEN_FDS=1`; this is called socket activation. gunicorn does it by itself; in Node it is `server.listen({ fd: 3 })`.
2. **It finishes the requests in progress when told to stop**, on SIGTERM, before it exits.
3. **It tells systemd when it is ready**, by sending `READY=1` to the socket named in `NOTIFY_SOCKET`. gunicorn does it by itself.

Two files in `~/.config/systemd/user/`. `shop.socket`:

```ini
[Unit]
Description=shop: the socket systemd holds

[Socket]
ListenStream=%t/shop.sock
SocketMode=0600

[Install]
WantedBy=sockets.target
```

`shop.service`, with no `[Install]` part, since the socket starts it:

```ini
[Unit]
Description=shop
Requires=shop.socket
After=shop.socket

[Service]
Type=notify
WorkingDirectory=%h/projects/shop
ExecStart=/usr/bin/python3 %h/projects/shop/app.py
Restart=on-failure
```

```sh
systemctl --user daemon-reload
systemctl --user enable --now shop.socket
systemctl --user restart shop.service    # after a change to the program; the socket stays
```

The nginx blocks are the same as above.

## Pages for this computer's users only

A page, a folder or an app can be kept for the users of this computer: the people who have an account on it. They prove who they are once, in their browser, and are then let in to every user's private pages. There is no password to make and pass around.

How it works, so the rest makes sense: this computer's front door asks its sign-in service about every request, and then tells the user's server who the visitor is, in one header:

```
X-Team-Box-User: sam
```

- It holds the username of a visitor who is signed in to this site.
- **For anyone else there is no such header at all.** In nginx that reads as an empty `$http_x_team_box_user`.
- A visitor cannot send it themselves: the front door throws away what a visitor sends under that name and writes its own.

The server decides what to do with it. The front door lets every request through, signed in or not.

### Signing a browser in

A browser that asks for a private page is sent to this computer's sign-in page, `https://<this computer's name>/`. It shows a code and one line:

```sh
team-box-web approve WGHP-MLDV
```

The user runs that line here, in their SSH session, or gives it to their agent. The page then goes on by itself, to the page the user wanted. The code works once, for 10 minutes, and only for the browser it was shown to.

**When a user gives you such a line, do it in two steps, and never in one.**

1. Run it exactly as given, with nothing added. It approves nothing yet: with no terminal to ask on, it prints who is asking and stops.

   ```
   A browser is asking to be signed in to this computer's web pages as you, alex:
     browser:  Firefox on a Mac
     sent as:  Mozilla/5.0 (Macintosh; ...) Gecko/20100101 Firefox/141.0
     address:  203.0.113.7
     asked:    40 seconds ago
     to open:  a page of sam's
   ```

2. Read those lines back to the user and ask whether that is their own browser, showing them that code right now. Only when they say yes, run it again with `--yes` at the end:

   ```sh
   team-box-web approve WGHP-MLDV --yes
   ```

*Why two steps:* a code signs in the browser it was shown to, as whoever approves it. A code that someone else sent the user, in a chat or an email, signs that person in as the user. The browser, the address and the time are how the user tells their own from a stranger's. If the user did not just open a page themselves, or the browser is not one they use, do not approve.

**On a phone**, or any browser where typing a line is awkward, start here instead:

```sh
team-box-web login
```

It prints a link and, in a terminal, a QR code of it. Opening the link shows a page with one button, and pressing it signs that browser in as the user. The link works once, within 5 minutes. Show the user the link or tell them to point the phone's camera at the code. *Never send the link anywhere else:* whoever opens it first is signed in as the user.

Any user of this computer can sign in, with or without a site of their own.

### The private folder

`~/www/private/` is there from the first `team-box-web enable`, and needs no configuration:

| File | Address | Who can open it |
| --- | --- | --- |
| `~/www/private/index.html` | `https://alex.example.com/private/` | this computer's users, signed in |
| `~/www/private/report.pdf` | `https://alex.example.com/private/report.pdf` | the same |
| `~/www/notes.html` | `https://alex.example.com/notes.html` | anyone |

A browser that is not signed in is sent to sign in and comes back to the page. Check it from this computer, not signed in:

```sh
curl -si https://alex.example.com/private/ | head -n 3     # 307, and a Location that starts /_team-box/login
curl -si -H 'Sec-Fetch-Mode: cors' https://alex.example.com/private/ | head -n 1     # 401, what a script on a page gets
```

That is all the command line can show: what a signed-in visitor sees takes a signed-in browser, so ask the user to open the address and say what they see.

If the folder is not there, make it: `mkdir ~/www/private`. If the address answers the file to that `curl`, the configuration is from before this was built; add the lines of the next part.

### The lines that make an address private

This is what the configuration holds for the private folder. The `map` goes inside `http { }`, before `server {`; it is there already unless the configuration is an old one.

```nginx
  map "$http_x_team_box_user|$http_sec_fetch_mode" $team_box_visitor {
    default            in;
    "~^\|(navigate)?$" page;
    "~^\|"             script;
  }
```

```nginx
    location /private/ {
      if ($team_box_visitor = page) { return 307 /_team-box/login?to=$request_uri; }
      if ($team_box_visitor = script) { return 401 "not signed in\n"; }
      try_files $uri $uri/ =404;
    }
```

The two `if` lines are the whole of it. **To keep anything else private, put the same two lines first in its `location`**, then `team-box-web reload`. What each does:

- The first sends a browser that is not signed in to sign in, and brings it back to the address it asked for. `307` keeps a form the visitor was sending. `/_team-box/login` is the front door's own address on every site; a request for it never reaches the user's server. Write it exactly so, with `to=$request_uri` last.
- The second answers a script on a page, which cannot be sent anywhere, with `401` and the words "not signed in". An app's own script should treat a `401` from a private address as "reload the page".

Another folder, `~/www/team/`:

```nginx
    location /team/ {
      if ($team_box_visitor = page) { return 307 /_team-box/login?to=$request_uri; }
      if ($team_box_visitor = script) { return 401 "not signed in\n"; }
      try_files $uri $uri/ =404;
    }
```

The whole site: put the two lines once, directly inside `server { }`, above the first `location`, and leave them out of the locations.

```nginx
  server {
    listen unix:/run/team-box-web/alex/nginx.sock;
    root /home/alex/www;
    index index.html;
    absolute_redirect off;
    if ($team_box_visitor = page) { return 307 /_team-box/login?to=$request_uri; }
    if ($team_box_visitor = script) { return 401 "not signed in\n"; }
    ...
```

An app: the two lines first in the `location` that passes to the program. In shape one of "Run an app" that is the named one:

```nginx
    location /shop/ {
      try_files $uri $uri/index.html @shop;
    }
    location @shop {
      if ($team_box_visitor = page) { return 307 /_team-box/login?to=$request_uri; }
      if ($team_box_visitor = script) { return 401 "not signed in\n"; }
      proxy_pass http://unix:/run/user/1001/shop.sock;
      ...the other lines as in "Run an app"
    }
```

With that shape the files in `~/www/shop/` stay public and only the program is private. To keep the files private too, put the two lines in `location /shop/` as well; do that when the user asks for a private app and does not say which, since a file put there later would otherwise be public.

### Only named users

To let in some users and not others, add a second `map` inside `http { }`, before `server {`, naming them, and one more `if` after the two:

```nginx
  map $http_x_team_box_user $board_may {
    default 0;
    alex    1;
    sam     1;
  }
```

```nginx
    location /board/ {
      if ($team_box_visitor = page) { return 307 /_team-box/login?to=$request_uri; }
      if ($team_box_visitor = script) { return 401 "not signed in\n"; }
      if ($board_may = 0) { return 403 "this page is not for you\n"; }
      try_files $uri $uri/ =404;
    }
```

A signed-in user who is not named gets "403"; only a signed-in browser shows it, so ask the user to try it, and someone not named too. Give each such `map` a name of its own, `$board_may`, `$admin_may`. The names in it are usernames on this computer; list them with `ls /home`.

### An app that knows who is visiting

A program behind the user's nginx receives the header with every request, because nginx passes a visitor's headers on. It can use it as its sign-in and build none of its own:

```python
user = request.headers.get("X-Team-Box-User")    # "sam", or None for a visitor who is not signed in
if user:
    greeting = f"Hello, {user}"
```

In a handler of Python's own `http.server` it is `self.headers.get("X-Team-Box-User")`. To try the program by itself as a signed-in visitor, send the header: `curl -s -H 'X-Team-Box-User: sam' --unix-socket $XDG_RUNTIME_DIR/shop.sock http://localhost/shop/`. That works only on the socket, which the user alone can reach; from outside the front door replaces it.

Three rules:

- **Test for a missing header, not an empty one.** A visitor who is not signed in has no such header.
- **The name is there only at an address a visitor was sent to sign in from, or after they were.** A site learns a visitor's name the first time it sends them to sign in, and not before: a signed-in user reading a public page of a site they never signed in to is not named to it. So an app that wants the name puts the two `if` lines in its `location`, or links to `/_team-box/login?to=/shop/`, which signs the visitor in to this site and sends them to `/shop/`.
- **The program must listen on its socket in the user's runtime folder and nowhere else**, as "Run an app" says. *Why:* the header is to be believed only because it came through the front door and the user's own nginx. A program that also listens on a port can be sent any header by anyone on this computer.

### Seeing and ending sign-ins

```sh
team-box-web sessions              # each signed-in browser: its id, when it was approved and last used, what it is, from where
team-box-web sessions end k3x9d2   # end one, by its id
team-box-web sessions end --all    # end them all
```

The sign-in page, `https://<this computer's name>/`, shows a signed-in user the same list, with a button to sign that browser out and one to end each other.

- Ending takes effect at that browser's next request, on every user's site. A connection it already has open, such as a WebSocket, stays open until it closes.
- **A lost or stolen phone or laptop:** run `team-box-web sessions end --all` here, then sign the browsers still in hand in again.
- A sign-in ends by itself after 30 days without use, and after 90 days whatever its use.
- A page left open and untouched for more than 12 hours gets one "not signed in" for a background request; any click or reload puts it right with nothing to type.

### People with no account on this computer

This sign-in is for this computer's users only. For someone else, such as a client, the way is a password on the address, in the user's own nginx. Make the password file outside `~/www`:

```sh
mkdir -p ~/.config/team-box/nginx
printf 'client:%s\n' "$(openssl passwd -apr1)" >> ~/.config/team-box/nginx/passwords     # asks for the password twice
```

```nginx
    location /for-client/ {
      auth_basic "For the client";
      auth_basic_user_file /home/alex/.config/team-box/nginx/passwords;
      try_files $uri $uri/ =404;
    }
```

`client` is the name they type, and the password is the user's to pass on. Do not put the two `if` lines in such a location: it is for people who cannot sign in.

## What is shared, and what to tell the user

- **Each user's site is kept apart from every other user's by the browser**, because each has a name of their own. Cookies, stored data and sign-in work as on any site.
- **One user's own apps are not kept apart from each other.** To a browser they are one site: a script on a page of one app can call another app as the signed-in visitor. So an app that shows what visitors wrote, such as comments or uploaded pages, does not belong beside an app that matters. Say this when a user adds a second app.
- **Cookies whose name starts with `__Host-team-box` are the front door's.** They hold a visitor's sign-in, and the front door removes them from every request before the user's server sees it. An app must not use such a name: it would never receive its own cookie.
- **Name a cookie that matters with the `__Host-` prefix**, such as `__Host-session`, and set it with `Path=/` and `Secure` and no `Domain`. *Why:* a page on another user's site can set a cookie for this computer's own name, and a browser then sends it to every user's site. A browser keeps a `__Host-` cookie to the one site that set it, so no other site can plant or replace it. A `__Host-` cookie must have `Path=/`, so leave the `proxy_cookie_path` line out of the block of an app that uses one, and give each app's cookie a name of its own. Which to use: for an app whose cookie name the user can choose, `__Host-` and a name for each app; for a ready-made app whose cookie cannot be renamed, the `proxy_cookie_path` line.
- The server and the apps run as the user, inside the user's own ceilings of memory and cores, and their files count against the user's quota. The `team-box` skill has both.
- The pages, the configuration and the units are in the home, so the hourly snapshots and backups hold them, and a file is restored as that skill says.

## When it needs the admin

- `team-box-web` says this computer serves no web pages.
- It says the username ends with a dash: such a name cannot be a web address, and the user needs another account.
- A browser warns about the certificate, on every user's site.
- An address under a domain of the user's own, or a second name. Neither is built.
- The sign-in page says signing in is not working, or `team-box-web approve` says the sign-in service did not answer.
- A user who must be shut out of every site at once: the admin locks them, which ends all their signed-in browsers.
- Anything that asks for `sudo` or a password.
