#!/usr/bin/env python3
"""The sign-in service of a box that serves web pages.

A user of the box signs a browser in by approving a code from their SSH
session. The front door asks this service who the visitor is before it
forwards a request to a person's site, and tells the site in one header.

It is the one program of the box that answers requests from the internet, so
it is small, uses Python's standard library alone, and takes requests from
two places and no other. systemd makes both sockets and hands them over; the
service itself listens on no network address and has no network.

  The front's socket, /run/team-box-signin/front.sock, which only the front
  door's workers can open. HTTP, and never a request body: the front sends
  none. The front says which site a request is for in X-Team-Box-Site, which
  is empty for the box's own name, and the visitor's address in
  X-Forwarded-For; it sets both itself. Three kinds of request:

    /check       asked before every request to a person's site. Answers
                 200 always, with the visitor's username in X-Team-Box-User
                 when the site's cookie is good, and a renewed cookie in
                 X-Team-Box-Set-Cookie when it is past half its life.
    /site/...    the addresses the front keeps on every site, /_team-box/:
                 "login", which sends a visitor to the box's name, and
                 "accept", which gives the site its cookie.
    /box/...     the box's own name: the sign-in page, its script, "poll",
                 "finish", "site", "link/<token>" and "end".

  The users' socket, /run/team-box-signin/user.sock, which anyone on the box
  can open. One line of JSON in, one line out. Who is asking is never read
  from the message: it is the user number the kernel gives for whoever
  connected (SO_PEERCRED).

What it keeps is in its state folder on the root disk, readable by itself
and root: the sign-ins, with a hash of each cookie and never the cookie.
Codes, links and tickets are short-lived and kept in memory alone.
"""

import hashlib
import hmac
import html
import http.server
import json
import os
import pwd
import re
import secrets
import signal
import socket
import socketserver
import struct
import sys
import threading
import time

CONFIG = '/etc/team-box/config'
LOCKED = '/etc/team-box/locked'
STATE = os.path.join(os.environ.get('STATE_DIRECTORY', '/var/lib/team-box-signin'), 'sign-ins.json')

CODE_LIFE = 10 * 60          # a code, from when the page showed it
LINK_LIFE = 5 * 60           # a link made by "team-box-web login"
TICKET_LIFE = 60             # the step that gives a site its cookie
SITE_LIFE = 12 * 3600        # a site's own cookie
IDLE_LIFE = 30 * 86400       # a sign-in nobody used
WHOLE_LIFE = 90 * 86400      # a sign-in, whatever its use

# So the page cannot be used to fill the service: codes waiting at once.
CODES_PER_ADDRESS = 10
CODES_IN_ALL = 2000
SIGN_INS_PER_USER = 50
COOKIES_PER_SIGN_IN = 40
LINKS_PER_USER = 5
TICKETS_IN_ALL = 5000

MAIN = '__Host-team-box'
PENDING = '__Host-team-box-pending'
SITE = '__Host-team-box-site'

USERNAME = re.compile(r'^[a-z]([a-z0-9-]{0,29}[a-z0-9])?$')
CODE_LETTERS = 'BCDFGHJKLMNPQRSTVWXZ'
ID_LETTERS = 'abcdefghjkmnpqrstuvwxyz23456789'


def setting(name):
    with open(CONFIG) as f:
        for line in f:
            key, eq, value = line.strip().partition('=')
            if eq and key == name:
                return value.strip('\'"')
    return ''


DOMAIN = setting('DOMAIN')
ORIGIN = 'https://' + DOMAIN

lock = threading.RLock()
sign_ins = {}      # id -> user, made, used, agent, addr, main, key, sites {hash: [site, made]}
by_main = {}       # hash of a main cookie -> id
by_site = {}       # hash of a site cookie -> id
codes = {}         # code -> made, pending, agent, addr, site, to, user
by_pending = {}    # hash of a pending cookie -> code
tickets = {}       # hash of a ticket -> id, site, made
links = {}         # hash of a link's token -> user, made
unsaved = False


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


def note(text):
    print(text, file=sys.stderr, flush=True)


def clean(text, most=300):
    """What a visitor sent, made safe to show in a terminal or a list."""
    return ''.join(c for c in text if 32 <= ord(c) < 127)[:most]


# ------------------------------------------------------------- who is a user
#
# A person is an account numbered like one. Both files are read again only
# when they change, so asking costs one look at each file's date.

seen = {}


def fresh(path, read):
    try:
        st = os.stat(path)
        stamp = (st.st_mtime_ns, st.st_size, st.st_ino)
    except OSError:
        stamp = None
    if path not in seen or seen[path][0] != stamp:
        seen[path] = (stamp, read() if stamp else set())
    return seen[path][1]


def people():
    return fresh('/etc/passwd', lambda: {p.pw_name for p in pwd.getpwall() if 1000 <= p.pw_uid < 60000})


def locked():
    def read():
        with open(LOCKED) as f:
            return set(f.read().split())
    return fresh(LOCKED, read)


def may_sign_in(user):
    return user in people() and user not in locked()


# ------------------------------------------------------------------ sign-ins

def save():
    global unsaved
    data = json.dumps({'version': 1, 'sign_ins': sign_ins})
    new = STATE + '.new'
    fd = os.open(new, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w') as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(new, STATE)
    unsaved = False


def load():
    try:
        with open(STATE) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return
    for sid, s in data.get('sign_ins', {}).items():
        sign_ins[sid] = s
        by_main[s['main']] = sid
        for h in s['sites']:
            by_site[h] = sid


def end(sid, why):
    s = sign_ins.pop(sid, None)
    if not s:
        return
    by_main.pop(s['main'], None)
    for h in s['sites']:
        by_site.pop(h, None)
    for h in [h for h, t in tickets.items() if t['id'] == sid]:
        del tickets[h]
    note(f'ended: {s["user"]} {sid} ({why})')
    save()


def alive(sid, now):
    """The sign-in, if it is still good. One that is not is dropped here."""
    s = sign_ins.get(sid)
    if not s:
        return None
    if not may_sign_in(s['user']):
        end(sid, 'no such user, or locked')
    elif now - s['used'] > IDLE_LIFE:
        end(sid, 'not used for 30 days')
    elif now - s['made'] > WHOLE_LIFE:
        end(sid, '90 days old')
    else:
        return s
    return None


def used(s, now):
    global unsaved
    s['used'] = int(now)
    unsaved = True


def begin(user, agent, addr, how):
    now = int(time.time())
    mine = sorted((s['used'], sid) for sid, s in sign_ins.items() if s['user'] == user)
    while len(mine) >= SIGN_INS_PER_USER:
        end(mine.pop(0)[1], 'too many; the least used went')
    while True:
        sid = ''.join(secrets.choice(ID_LETTERS) for _ in range(6))
        if sid not in sign_ins:
            break
    token = secrets.token_urlsafe(32)
    sign_ins[sid] = {'user': user, 'made': now, 'used': now, 'agent': clean(agent), 'addr': clean(addr, 64),
                     'main': digest(token), 'key': secrets.token_urlsafe(16), 'sites': {}}
    by_main[digest(token)] = sid
    note(f'signed in: {user} {sid} by {how} from {clean(addr, 64)}')
    save()
    return token


def site_cookie(sid, site, now):
    s = sign_ins[sid]
    while len(s['sites']) >= COOKIES_PER_SIGN_IN:
        oldest = min(s['sites'], key=lambda h: s['sites'][h][1])
        del s['sites'][oldest]
        by_site.pop(oldest, None)
    token = secrets.token_urlsafe(32)
    s['sites'][digest(token)] = [site, int(now)]
    by_site[digest(token)] = sid
    return token


def tidy():
    """Drop what has run out, and write down when each sign-in was last used."""
    now = time.time()
    with lock:
        for code in [c for c, v in codes.items() if now - v['made'] > CODE_LIFE]:
            by_pending.pop(codes.pop(code)['pending'], None)
        for h in [h for h, v in tickets.items() if now - v['made'] > TICKET_LIFE]:
            del tickets[h]
        for h in [h for h, v in links.items() if now - v['made'] > LINK_LIFE]:
            del links[h]
        for sid in list(sign_ins):
            s = alive(sid, now)
            if s:
                for h in [h for h, v in s['sites'].items() if now - v[1] > SITE_LIFE]:
                    del s['sites'][h]
                    by_site.pop(h, None)
        if unsaved:
            save()


def cookie(name, value, life):
    return f'{name}={value}; Path=/; Max-Age={int(life)}; Secure; HttpOnly; SameSite=Lax'


def good_path(to):
    """Where a visitor is sent after signing in: a path on a site, nothing else."""
    if to.startswith('/') and not to.startswith('//') and '\\' not in to and len(to) <= 2048 \
            and all(33 <= ord(c) <= 126 for c in to):
        return to
    return '/'


def browser(agent):
    """A few words for a browser, from what it calls itself."""
    name = next((n for mark, n in (('Edg', 'Edge'), ('OPR', 'Opera'), ('Firefox', 'Firefox'), ('FxiOS', 'Firefox'),
                                   ('CriOS', 'Chrome'), ('Chrome', 'Chrome'), ('Safari', 'Safari'), ('curl', 'curl'))
                 if mark in agent), 'a browser')
    where = next((n for mark, n in (('iPhone', 'an iPhone'), ('iPad', 'an iPad'), ('Android', 'Android'),
                                    ('Windows', 'Windows'), ('Mac OS X', 'a Mac'), ('Linux', 'Linux'))
                  if mark in agent), '')
    return f'{name} on {where}' if where else name


# ------------------------------------------------------------------ the pages

STYLE = '''body{font:17px/1.5 system-ui,sans-serif;max-width:34em;margin:3em auto;padding:0 1em;color:#222}
code,pre{font:18px/1.4 ui-monospace,monospace;background:#f2f2f2;padding:.2em .4em;border-radius:4px}
pre{padding:.8em;overflow-x:auto}table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:.3em .6em .3em 0;
border-bottom:1px solid #ddd;font-size:15px}button{font:inherit;padding:.3em .8em}.quiet{color:#666;font-size:15px}'''

WAIT_JS = '''var busy = false;
function ask() {
  if (busy) return;
  busy = true;
  fetch('/poll', {cache: 'no-store', credentials: 'same-origin'})
    .then(function (r) { return r.json(); })
    .then(function (j) {
      busy = false;
      if (j.state == 'approved') location.replace('/finish');
      if (j.state == 'gone') location.reload();
    })
    .catch(function () { busy = false; });
}
setInterval(ask, 2000);
document.addEventListener('visibilitychange', function () { if (!document.hidden) ask(); });
window.addEventListener('pageshow', ask);
'''


def page(title, body, head=''):
    return (f'<!doctype html><html lang="en"><meta charset="utf-8">'
            f'<meta name="viewport" content="width=device-width, initial-scale=1">'
            f'<title>{html.escape(title)}</title><style>{STYLE}</style>{head}<h1>{html.escape(title)}</h1>{body}</html>')


def when(seconds):
    return time.strftime('%Y-%m-%d %H:%M UTC', time.gmtime(seconds))


class Front(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    timeout = 120
    server_version = 'team-box-signin'
    sys_version = ''

    def log_message(self, *args):
        pass

    def address_string(self):
        return 'front'

    def cookies(self):
        found = {}
        for part in (self.headers.get('Cookie') or '').split(';'):
            name, eq, value = part.strip().partition('=')
            if eq and name not in found:
                found[name] = value
        return found

    def answer(self, status, body='', headers=(), kind='text/html; charset=utf-8'):
        data = body.encode()
        self.send_response(status)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('X-Frame-Options', 'DENY')
        # Not 'no-referrer': with it a browser sends 'Origin: null' with this page's own forms,
        # and from_here would refuse its buttons.
        self.send_header('Referrer-Policy', 'same-origin')
        self.send_header('Content-Security-Policy',
                         "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self'; "
                         "form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
        for name, value in headers:
            self.send_header(name, value)
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(data)

    def go(self, where, headers=(), status=307):
        self.answer(status, '', [('Location', where)] + list(headers))

    def refuse(self, status, title, words):
        self.answer(status, page(title, f'<p>{html.escape(words)}</p>'))

    def visitor(self, now):
        """The sign-in this browser holds on the box's name, if it is good."""
        sid = by_main.get(digest(self.cookies().get(MAIN, '')))
        s = alive(sid, now)
        return (sid, s) if s else (None, None)

    def from_here(self):
        """A request that changes something must come from the sign-in page."""
        origin = self.headers.get('Origin')
        site = self.headers.get('Sec-Fetch-Site')
        return self.command == 'POST' and origin in (None, ORIGIN) and site in (None, 'same-origin')

    def do_GET(self):
        try:
            with lock:
                self.route()
        except (BrokenPipeError, ConnectionResetError):
            pass

    do_POST = do_HEAD = do_PUT = do_DELETE = do_PATCH = do_OPTIONS = do_GET

    def route(self):
        site = self.headers.get('X-Team-Box-Site', '')
        path, _, query = self.path.partition('?')
        now = time.time()
        if path == '/check':
            return self.check(site, now)
        if path.startswith('/site/') and USERNAME.match(site):
            return self.on_site(site, path[5:], query, now)
        if path.startswith('/box/') and not site:
            return self.on_box(path[4:], query, now)
        return self.refuse(404, 'Not found', 'There is nothing at this address.')

    # Asked by the front before every request to a person's site.
    def check(self, site, now):
        user = renewed = ''
        h = digest(self.cookies().get(SITE, ''))
        sid = by_site.get(h)
        s = alive(sid, now)
        if s and h in s['sites'] and s['sites'][h][0] == site and now - s['sites'][h][1] < SITE_LIFE:
            user = s['user']
            used(s, now)
            if now - s['sites'][h][1] > SITE_LIFE / 2:
                renewed = cookie(SITE, site_cookie(sid, site, now), SITE_LIFE)
        self.send_response(200)
        self.send_header('Content-Length', '0')
        self.send_header('X-Team-Box-User', user)
        self.send_header('X-Team-Box-Set-Cookie', renewed)
        self.end_headers()

    # The addresses the front keeps on every person's site.
    def on_site(self, site, path, query, now):
        if path == '/login':
            to = good_path(query[3:]) if query.startswith('to=') else '/'
            return self.go(f'{ORIGIN}/site?site={site}&to={to}')
        if path == '/accept':
            m = re.match(r'^t=([A-Za-z0-9_-]+)&to=(.*)$', query, re.S)
            t = tickets.pop(digest(m.group(1)), None) if m else None
            if not t or t['site'] != site or now - t['made'] > TICKET_LIFE or not alive(t['id'], now):
                return self.refuse(403, 'Not signed in', 'This step of signing in has been used or has run out. '
                                   'Go back to the page you wanted and try again.')
            token = site_cookie(t['id'], site, now)
            used(sign_ins[t['id']], now)
            return self.go(good_path(m.group(2)), [('Set-Cookie', cookie(SITE, token, SITE_LIFE))])
        return self.refuse(404, 'Not found', 'There is nothing at this address.')

    # The box's own name.
    def on_box(self, path, query, now):
        if path == '/wait.js':
            return self.answer(200, WAIT_JS, kind='text/javascript; charset=utf-8')
        if path == '/site':
            return self.to_site(query, now)
        if path == '/poll':
            c = codes.get(by_pending.get(digest(self.cookies().get(PENDING, ''))))
            state = 'gone' if not c or now - c['made'] > CODE_LIFE else 'approved' if c['user'] else 'waiting'
            return self.answer(200, json.dumps({'state': state}), kind='application/json')
        if path == '/finish':
            return self.finish_code(now)
        if path.startswith('/link/'):
            return self.link(path[6:], now)
        if path == '/end':
            return self.end_one(query, now)
        if path == '/':
            return self.front_page(query, now)
        return self.refuse(404, 'Not found', 'There is nothing at this address.')

    def to_site(self, query, now):
        m = re.match(r'^site=([a-z0-9-]+)&to=(.*)$', query, re.S)
        if not m or m.group(1) not in people():
            return self.refuse(400, 'Not found', 'This address is not one the sign-in page gives out.')
        site, to = m.group(1), good_path(m.group(2))
        sid, s = self.visitor(now)
        if not s:
            return self.go(f'/?site={site}&to={to}', status=303)
        used(s, now)
        while len(tickets) >= TICKETS_IN_ALL:
            del tickets[min(tickets, key=lambda h: tickets[h]['made'])]
        ticket = secrets.token_urlsafe(24)
        tickets[digest(ticket)] = {'id': sid, 'site': site, 'made': now}
        return self.go(f'https://{site}.{DOMAIN}/_team-box/accept?t={ticket}&to={to}')

    def finish_code(self, now):
        h = digest(self.cookies().get(PENDING, ''))
        code = by_pending.get(h)
        c = codes.get(code)
        if not c or not c['user'] or now - c['made'] > CODE_LIFE or not may_sign_in(c['user']):
            return self.go('/', status=303)
        del codes[code], by_pending[h]
        token = begin(c['user'], c['agent'], c['addr'], 'a code')
        where = f'/site?site={c["site"]}&to={c["to"]}' if c['site'] else '/'
        self.go(where, [('Set-Cookie', cookie(MAIN, token, WHOLE_LIFE)), ('Set-Cookie', cookie(PENDING, '', 0))], status=303)

    def link(self, token, now):
        h = digest(token)
        entry = links.get(h)
        if not entry or now - entry['made'] > LINK_LIFE or not may_sign_in(entry['user']):
            return self.refuse(403, 'This link no longer works', 'It has been used or has run out. '
                               'Make a new one on the box with: team-box-web login')
        if self.command != 'POST':
            name = html.escape(entry['user'])
            return self.answer(200, page(f'Sign in as {name}', f'''<p>This signs this browser in to
{html.escape(DOMAIN)} as <b>{name}</b>. The link works once.</p>
<form method="post" action="/link/{html.escape(token)}"><button>Sign this browser in as {name}</button></form>'''))
        if not self.from_here():
            return self.refuse(403, 'Refused', 'This must be asked from the sign-in page itself.')
        del links[h]
        new = begin(entry['user'], self.headers.get('User-Agent', ''), self.headers.get('X-Forwarded-For', ''), 'a link')
        self.go('/', [('Set-Cookie', cookie(MAIN, new, WHOLE_LIFE))], status=303)

    def end_one(self, query, now):
        sid, s = self.visitor(now)
        m = re.match(r'^id=([a-z0-9]+)&k=([A-Za-z0-9_-]+)$', query)
        if not self.from_here() or not s or not m or not hmac.compare_digest(m.group(2), s['key']):
            return self.refuse(403, 'Refused', 'Signing out must be asked from the sign-in page itself.')
        other = sign_ins.get(m.group(1))
        if other and other['user'] == s['user']:
            end(m.group(1), 'ended from the sign-in page')
        self.go('/', status=303)

    def front_page(self, query, now):
        m = re.match(r'^site=([a-z0-9-]+)&to=(.*)$', query, re.S)
        site, to = (m.group(1), good_path(m.group(2))) if m and USERNAME.match(m.group(1)) else ('', '/')
        sid, s = self.visitor(now)
        if s:
            if site:
                return self.go(f'/site?site={site}&to={to}', status=303)
            used(s, now)
            return self.answer(200, self.signed_in_page(sid, s))
        h = digest(self.cookies().get(PENDING, ''))
        code = by_pending.get(h)
        c = codes.get(code)
        headers = []
        if c and now - c['made'] <= CODE_LIFE:
            c['site'], c['to'] = site, to
            if c['user']:
                return self.go('/finish', status=303)
        else:
            addr = clean(self.headers.get('X-Forwarded-For', ''), 64)
            live = [v for v in codes.values() if now - v['made'] <= CODE_LIFE]
            if len(live) >= CODES_IN_ALL or sum(v['addr'] == addr for v in live) >= CODES_PER_ADDRESS:
                return self.answer(429, page('Too many codes are waiting', '<p>Each lasts 10 minutes. Try again in a few.</p>'),
                                   [('Retry-After', '120')])
            code = '-'.join(''.join(secrets.choice(CODE_LETTERS) for _ in range(4)) for _ in range(2))
            token = secrets.token_urlsafe(32)
            codes[code] = {'made': now, 'pending': digest(token), 'user': None, 'site': site, 'to': to, 'addr': addr,
                           'agent': clean(self.headers.get('User-Agent', ''))}
            by_pending[digest(token)] = code
            headers.append(('Set-Cookie', cookie(PENDING, token, CODE_LIFE)))
        body = f'''<p>This page is for the users of <b>{html.escape(DOMAIN)}</b>. To sign this browser in, run this
on that computer, in your SSH session, or give the line to your agent there:</p>
<pre>team-box-web approve <span id="code">{code}</span></pre>
<p>This page goes on by itself once you have. The code works once, for 10 minutes, and only for this browser.</p>
<p class="quiet">On a phone it is easier the other way round: run <code>team-box-web login</code> on the computer
and point the phone's camera at what it shows.</p>'''
        head = '<noscript><meta http-equiv="refresh" content="4"></noscript><script src="/wait.js"></script>'
        self.answer(200, page('Sign in', body, head), headers)

    def signed_in_page(self, sid, s):
        rows = ''
        mine = sorted(((v['used'], k, v) for k, v in sign_ins.items() if v['user'] == s['user']), reverse=True)
        for _, k, v in mine:
            label = 'Sign out' if k == sid else 'End'
            rows += (f'<tr><td>{html.escape(browser(v["agent"]))}{" (this browser)" if k == sid else ""}</td>'
                     f'<td>{when(v["made"])}</td><td>{when(v["used"])}</td><td>{html.escape(v["addr"])}</td>'
                     f'<td><form method="post" action="/end?id={k}&amp;k={s["key"]}"><button>{label}</button></form></td></tr>')
        return page(f'Signed in as {s["user"]}', f'''<p>This browser is signed in to {html.escape(DOMAIN)} as
<b>{html.escape(s["user"])}</b>. Pages that the people here keep for its users now open for you.</p>
<h2>Your signed-in browsers</h2>
<table><tr><th>Browser</th><th>Approved</th><th>Last used</th><th>From</th><th></th></tr>{rows}</table>
<p class="quiet">A sign-in ends after 30 days without use, and after 90 days whatever its use. On the computer,
<code>team-box-web sessions</code> lists these too.</p>''')


class FrontServer(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def __init__(self, listening):
        super().__init__('', Front, bind_and_activate=False)
        self.socket.close()
        self.socket = listening


# ------------------------------------------------------- the users' commands

def command(conn):
    """One request from a user of the box, over the users' socket."""
    conn.settimeout(10)
    _, uid, _ = struct.unpack('3i', conn.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize('3i')))
    try:
        ask = json.loads(conn.makefile('r').readline(4096))
        with lock:
            out = answer(uid, ask if isinstance(ask, dict) else {})
    except (ValueError, OSError):
        out = {'error': 'that was not understood'}
    try:
        conn.sendall((json.dumps(out) + '\n').encode())
    except OSError:
        pass
    conn.close()


def answer(uid, ask):
    now = time.time()
    root = uid == 0
    try:
        user = pwd.getpwuid(uid).pw_name
    except KeyError:
        user = ''
    person = user in people()
    what = ask.get('do')

    # An admin, as root, may look at and end anyone's sign-ins, and no more.
    if what == 'count' and root:
        count = {}
        for sid in list(sign_ins):
            s = alive(sid, now)
            if s:
                count[s['user']] = count.get(s['user'], 0) + 1
        return {'count': count}
    if what in ('sessions', 'end') and root:
        user = str(ask.get('user', ''))
        if user not in people() and not any(s['user'] == user for s in sign_ins.values()):
            return {'error': f'there is no user {clean(user, 40)}'}
    elif not person:
        return {'error': 'this is for the users of this computer'}
    elif user in locked():
        return {'error': 'you are locked out of this computer'}

    if what in ('look', 'approve'):
        code = re.sub(r'[^A-Z]', '', str(ask.get('code', '')).upper())
        code = code[:4] + '-' + code[4:]
        c = codes.get(code)
        if root or not c or c['user'] or now - c['made'] > CODE_LIFE:
            return {'error': 'there is no such code waiting: it was mistyped, has been used, or ran out after its 10 minutes'}
        if what == 'approve':
            c['user'] = user
            note(f'approved: {user} approved a code asked from {c["addr"]}')
        return {'user': user, 'browser': browser(c['agent']), 'agent': c['agent'], 'addr': c['addr'],
                'made': int(c['made']), 'age': int(now - c['made']), 'site': c['site'], 'approved': what == 'approve'}
    if what == 'login' and not root:
        mine = sorted((v['made'], h) for h, v in links.items() if v['user'] == user)
        while len(mine) >= LINKS_PER_USER:
            del links[mine.pop(0)[1]]
        token = secrets.token_urlsafe(18)
        links[digest(token)] = {'user': user, 'made': now}
        return {'user': user, 'link': f'{ORIGIN}/link/{token}', 'minutes': LINK_LIFE // 60}
    if what == 'sessions':
        return {'user': user, 'sessions': [
            {'id': sid, 'made': s['made'], 'used': s['used'], 'browser': browser(s['agent']), 'addr': s['addr']}
            for sid, s in sorted(sign_ins.items(), key=lambda kv: -kv[1]['used']) if s['user'] == user and alive(sid, now)]}
    if what == 'end':
        mine = [sid for sid, s in sign_ins.items() if s['user'] == user]
        which = mine if ask.get('all') else [sid for sid in mine if sid == ask.get('id')]
        if not which and not ask.get('all'):
            return {'error': f'{user} has no sign-in with that id; list them with: team-box-web sessions'}
        for sid in which:
            end(sid, 'ended by root' if root else 'ended by its user')
        return {'user': user, 'ended': which}
    return {'error': 'that was not understood'}


def commands(listening):
    while True:
        conn, _ = listening.accept()
        threading.Thread(target=command, args=(conn,), daemon=True).start()


def every_minute():
    while True:
        time.sleep(60)
        try:
            tidy()
        except Exception as problem:  # keep the service answering
            note(f'tidying failed: {problem}')


def stop(*_):
    with lock:
        if unsaved:
            save()
    os._exit(0)


def main():
    names = os.environ.get('LISTEN_FDNAMES', '').split(':')
    if int(os.environ.get('LISTEN_FDS', '0')) != 2 or sorted(names) != ['front', 'user']:
        sys.exit('team-box-signin: this is started by systemd, which hands it its two sockets')
    if not DOMAIN:
        sys.exit('team-box-signin: the box has no name')
    held = {name: socket.socket(fileno=3 + i) for i, name in enumerate(names)}
    load()
    tidy()
    signal.signal(signal.SIGTERM, stop)
    threading.Thread(target=commands, args=(held['user'],), daemon=True).start()
    threading.Thread(target=every_minute, daemon=True).start()
    FrontServer(held['front']).serve_forever()


if __name__ == '__main__':
    main()
