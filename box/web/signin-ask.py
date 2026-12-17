#!/usr/bin/env python3
"""The part of team-box-web that speaks to the sign-in service: approve,
login and sessions. Run by team-box-web, never by hand. It sends one line to
the service's socket for users and shows the answer; the service takes who is
asking from the kernel, so nothing here says who the user is.
"""

import json
import os
import socket
import subprocess
import sys
import time

SOCKET = '/run/team-box-signin/user.sock'


def die(problem, to_do=''):
    print(f'team-box-web: {problem}', file=sys.stderr)
    if to_do:
        print(f'What to do: {to_do}', file=sys.stderr)
    sys.exit(1)


def usage():
    print('''usage: team-box-web approve CODE [--yes]   sign in the browser that shows this code, as you
       team-box-web login                 a link, and a QR code of it, that signs a browser in as you
       team-box-web sessions              your signed-in browsers
       team-box-web sessions end ID       end one of them
       team-box-web sessions end --all    end them all''', file=sys.stderr)
    if os.getuid() == 0:
        print('       as root, add --user NAME to "sessions": that user\'s, in place of your own', file=sys.stderr)
    sys.exit(2)


def ask(**what):
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(15)
            s.connect(SOCKET)
            s.sendall((json.dumps(what) + '\n').encode())
            out = json.loads(s.makefile().readline())
    except (OSError, ValueError):
        die('the sign-in service of this computer did not answer', 'tell the admin: its state is in "sudo team-box-status"')
    if 'error' in out:
        die(out['error'])
    return out


def ago(seconds):
    if seconds < 90:
        return f'{int(seconds)} seconds ago'
    return f'{int(seconds // 60)} minutes ago'


def when(seconds):
    return time.strftime('%Y-%m-%d %H:%M', time.gmtime(seconds))


def approve(args):
    yes = '--yes' in args
    args = [a for a in args if a != '--yes']
    if len(args) != 1:
        usage()
    seen = ask(do='look', code=args[0])
    print(f'A browser is asking to be signed in to this computer\'s web pages as you, {seen["user"]}:')
    print(f'  browser:  {seen["browser"]}')
    print(f'  sent as:  {seen["agent"] or "(it did not say)"}')
    print(f'  address:  {seen["addr"]}')
    print(f'  asked:    {ago(seen["age"])}')
    if seen['site']:
        print(f'  to open:  a page of {seen["site"]}\'s')
    print('Approve it only if that is your own browser, showing this code to you now.')
    print('A code that someone sent you signs that person in as you.')
    if not yes:
        if not sys.stdin.isatty():
            die('nothing was approved: there is no terminal to ask you on',
                'read the lines above to the user; when they say that browser is theirs, run it again with --yes at the end')
        try:
            reply = input(f'Sign that browser in as {seen["user"]}? [y/N] ')
        except (EOFError, KeyboardInterrupt):
            reply = ''
        if reply.strip().lower() not in ('y', 'yes'):
            print('nothing was approved; the browser is not signed in')
            sys.exit(1)
    ask(do='approve', code=args[0])
    print(f'approved: that browser is signed in as {seen["user"]}, and its page goes on by itself')
    print('see and end your signed-in browsers with: team-box-web sessions')


def login(args):
    if args:
        usage()
    out = ask(do='login')
    code = subprocess.run(['qrencode', '-t', 'ANSIUTF8', '-m', '2', out['link']], capture_output=True, text=True)
    if code.returncode == 0 and sys.stdout.isatty():
        print(code.stdout, end='')
    print(f'Open this in the browser to sign in as {out["user"]}, or point a phone\'s camera at the code above:')
    print(f'  {out["link"]}')
    print(f'It works once, within {out["minutes"]} minutes. The page it opens has one button, which signs that browser in.')
    print('Whoever opens it first is signed in as you: do not pass it on.')


def sessions(args):
    user = None
    if '--user' in args:
        at = args.index('--user')
        if os.getuid() != 0 or at + 1 >= len(args):
            usage()
        user = args[at + 1]
        del args[at:at + 2]
    if os.getuid() == 0 and user is None:
        die('as root, say whose', 'add --user NAME')
    extra = {'user': user} if user else {}
    if not args:
        out = ask(do='sessions', **extra)
        if not out['sessions']:
            print(f'{out["user"]} has no signed-in browser')
            return
        print(f'{"ID":<8}{"APPROVED":<18}{"LAST USED":<18}{"BROWSER":<24}ADDRESS      (times in UTC)')
        for s in out['sessions']:
            print(f'{s["id"]:<8}{when(s["made"]):<18}{when(s["used"]):<18}{s["browser"]:<24}{s["addr"]}')
        print('end one with: team-box-web sessions end ID    all with: team-box-web sessions end --all')
    elif args[0] == 'end' and len(args) == 2:
        if args[1] == '--all':
            out = ask(do='end', all=True, **extra)
            print(f'ended every sign-in of {out["user"]}: {len(out["ended"])}')
        else:
            out = ask(do='end', id=args[1], **extra)
            print(f'ended the sign-in {out["ended"][0]} of {out["user"]}')
        print('it takes effect at that browser\'s next request, on every site; a connection it already has open stays until it closes')
    else:
        usage()


def main():
    if len(sys.argv) < 2:
        usage()
    {'approve': approve, 'login': login, 'sessions': sessions}.get(sys.argv[1], lambda _: usage())(sys.argv[2:])


if __name__ == '__main__':
    main()
