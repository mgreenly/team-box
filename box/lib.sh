# Shared by the box's scripts. Sourced, never run.
# shellcheck shell=bash
# shellcheck disable=SC2034

set -euo pipefail

DATA=/data
HOMES=$DATA/home
SNAPSHOTS=$DATA/snapshots
REPLACED=$DATA/replaced
RESTORING=$DATA/restoring
STATE=/etc/team-box
VAR=/var/lib/team-box
SKILLS=/opt/team-box/skill
# The team's shared folder: the subvolume, where it is mounted, and the name
# of the group every person is in and of the account that owns the folder.
TEAM=$DATA/team
TEAM_DIR=/srv/team
TEAM_NAME=team
TEAM_FILES=/opt/team-box/team

# DEPLOYMENT, DEFAULT_QUOTA, VERSION, DATA_DEVICE, DATA_IOPS, DATA_THROUGHPUT,
# SWAP_DEVICE, WEB, DOMAIN
# shellcheck disable=SC1091
. "$STATE/config"
# Whether the box serves web pages: no, yes, or staging, which is yes with a
# test certificate. DOMAIN is the box's name, which each address is under.
WEB=${WEB:-no}
DOMAIN=${DOMAIN:-}

die() {
  echo "team-box: $*" >&2
  exit 1
}

need_root() {
  [ "$(id -u)" -eq 0 ] || die "this must be run as root: put sudo in front of it"
}

# The repository address and the backup password. Root only.
load_backup_env() {
  set -a
  # shellcheck disable=SC1091
  . "$STATE/backup.env"
  set +a
  export RESTIC_CACHE_DIR=/var/cache/team-box-restic
}

valid_username() {
  [[ "$1" =~ ^[a-z][a-z0-9-]{0,30}$ ]] && [ "$1" != "$TEAM_NAME" ]
}

# A username is also a name on the web: each person's pages are at
# <username>.<the box's name>, and such a name cannot end with a dash. New
# users are held to it. A user from before the rule keeps their account, and
# every command still takes their name.
valid_new_username() {
  valid_username "$1" && [[ "$1" != *- ]]
}

valid_quota() {
  [[ "$1" =~ ^([0-9]+[KMGT]|none)$ ]]
}

# Every user of the box: a home on the data volume with an account behind it.
box_users() {
  local dir name
  for dir in "$HOMES"/*/; do
    [ -d "$dir" ] || continue
    name=$(basename "$dir")
    id -u "$name" >/dev/null 2>&1 && echo "$name"
  done
  return 0
}

# btrbk reads one section per home, so each user's snapshots land in a folder
# only that user can open.
write_btrbk_conf() {
  local name
  {
    echo "# Written by team-box. Changes made here are lost."
    echo "timestamp_format long"
    echo "snapshot_create always"
    echo "snapshot_preserve_min 1d"
    echo "snapshot_preserve 48h 14d 8w"
    echo "volume $DATA"
    for name in $(box_users); do
      echo "  subvolume home/$name"
      echo "    snapshot_dir snapshots/$name"
    done
    echo "  subvolume $TEAM_NAME"
    echo "    snapshot_dir snapshots/$TEAM_NAME"
  } > /etc/btrbk/btrbk.conf
}

# The folder that holds one user's snapshots: readable by that user only. The
# team folder's is made the same way, and is readable by everyone in the team.
make_snapshot_dir() {
  local name=$1
  mkdir -p "$SNAPSHOTS/$name"
  chown "root:$(id -gn "$name")" "$SNAPSHOTS/$name"
  chmod 750 "$SNAPSHOTS/$name"
}

# When a snapshot was taken, in seconds since 1970, read from its name:
# <user>.<YYYYMMDD>T<hhmm>, with _<n> after it for a second one in a minute.
snapshot_time() {
  local stamp=${1##*.}
  stamp=${stamp%%_*}
  date -u -d "${stamp:0:8} ${stamp:9:2}:${stamp:11:2}" +%s
}

# The newest snapshot of a user's home or of the team folder, or nothing.
latest_snapshot() {
  local name=$1 found
  found=$(find "$SNAPSHOTS/$name" -mindepth 1 -maxdepth 1 -type d -name "$name.*" 2>/dev/null | sort | tail -n 1)
  [ -n "$found" ] && echo "$found"
}

# Every person lingers: their slice lasts from boot to shutdown, signed in or
# not. What they leave in memory, such as a file in /dev/shm, stays charged to
# them and under their own maximum; their figures last for the recorder; and
# their own systemd timers run while they are away. The setting lives outside
# the home, in /var/lib/systemd/linger, so a restore of the box sets it again.
linger() {
  loginctl enable-linger "$1"
}

# ------------------------------------------------------------- locked users
#
# A locked user is named on a line of $LOCKED. They do not linger, so nothing
# of theirs starts at boot, and a restore of the box, which reads the same
# file from the system backup, leaves their lingering off. Lingering alone
# could not say it: a person may turn their own off.

LOCKED=$STATE/locked

is_locked() {
  [ -f "$LOCKED" ] && grep -qxF "$1" "$LOCKED"
}

mark_locked() {
  is_locked "$1" || echo "$1" >> "$LOCKED"
}

unmark_locked() {
  [ -f "$LOCKED" ] || return 0
  grep -vxF "$1" "$LOCKED" > "$LOCKED.new" || true
  mv "$LOCKED.new" "$LOCKED"
}

# Stop everything a user's own systemd runs, and keep it stopped across a
# restart: their database, their web server, their timers and any unit they
# wrote. Stopped in order by systemd, so a database writes everything out;
# what is left is ended by end_sessions afterwards. Which services were set
# to start is kept in the home.
stop_for_good() {
  loginctl disable-linger "$1" 2>/dev/null || true
  systemctl stop "user@$(id -u "$1").service" 2>/dev/null || true
}

# Let a locked user's services run again, as they were set to.
unlock() {
  unmark_locked "$1"
  linger "$1"
  systemctl reset-failed "user@$(id -u "$1").service" 2>/dev/null || true
  systemctl start "user@$(id -u "$1").service" 2>/dev/null || true
}

# A person's own services: their systemd, and everything it runs for them,
# such as their database and their timers. Their SSH sessions are not part of
# it. Stopped before a home is swapped for another, so nothing of theirs goes
# on writing into the home that was replaced; a cluster stopped this way
# writes everything out first.
services_running() {
  systemctl is-active --quiet "user@$(id -u "$1").service"
}

stop_services() {
  systemctl stop "user@$(id -u "$1").service"
}

start_services() {
  systemctl start "user@$(id -u "$1").service"
}

# Whether a person has an SSH session open: each is a scope of its own in
# their slice, beside their systemd.
signed_in() {
  compgen -G "/sys/fs/cgroup/user.slice/user-$(id -u "$1").slice/session-*.scope" >/dev/null
}

# Whether a person has a database, and whether it runs. Root only looks.
has_database() {
  [ -f "$HOMES/$1/.local/share/team-box/postgres/PG_VERSION" ]
}

database_running() {
  local uid
  uid=$(id -u "$1")
  [ -d "/sys/fs/cgroup/user.slice/user-$uid.slice/user@$uid.service/app.slice/team-box-postgres.service" ]
}

# ---------------------------------------------------------------- web pages
#
# On a box that serves pages, each person's own web server listens on a
# socket in a folder of theirs under $WEB_SOCKETS. The person owns the
# folder, so only they can put a socket there; its group is the one the
# front's workers run as, so the front can reach it; and it is closed to
# everyone else. It is in /run, so no socket outlives a restart, and
# systemd-tmpfiles makes the folders again at every boot from one file,
# written here from the list of users.

WEB_SOCKETS=/run/team-box-web
WEB_CONFIG=.config/team-box/nginx/nginx.conf

web_on() {
  [ "$WEB" != no ]
}

write_web_folders() {
  local name
  web_on || return 0
  {
    echo "# Written by team-box. Changes made here are lost."
    echo "d $WEB_SOCKETS 0755 root root -"
    for name in $(box_users); do
      echo "d $WEB_SOCKETS/$name 0750 $name www-data -"
    done
  } > /etc/tmpfiles.d/team-box-web.conf
  systemd-tmpfiles --create /etc/tmpfiles.d/team-box-web.conf
}

# Whether a person has set a web server up, and whether it runs. Root only looks.
has_web() {
  [ -f "$HOMES/$1/$WEB_CONFIG" ]
}

web_running() {
  local uid
  uid=$(id -u "$1")
  [ -d "/sys/fs/cgroup/user.slice/user-$uid.slice/user@$uid.service/app.slice/team-box-nginx.service" ]
}

# The sign-in service of a box that serves pages: whether it is there to be
# asked, and ending every signed-in browser of one user. The service also
# reads the list of locked users itself; this drops what it holds of them,
# so nothing of an earlier sign-in is left for a later one to bring back.
signin_listening() {
  web_on && [ -S /run/team-box-signin/user.sock ]
}

end_sign_ins() {
  signin_listening || return 0
  /usr/local/bin/team-box-web sessions end --all --user "$1" >/dev/null 2>&1 || true
}

# How many browsers each user has signed in, as "alex 2, sam 1", from the
# service itself. Fails when the service does not answer.
signed_in_browsers() {
  signin_listening || return 1
  python3 - <<'PY'
import json, socket, sys
try:
    s = socket.socket(socket.AF_UNIX)
    s.settimeout(10)
    s.connect('/run/team-box-signin/user.sock')
    s.sendall(b'{"do": "count"}\n')
    count = json.loads(s.makefile().readline())['count']
except (OSError, ValueError, KeyError):
    sys.exit(1)
print(', '.join(f'{user} {n}' for user, n in sorted(count.items())))
PY
}

# ---------------------------------------------------------------- containers
#
# Each person has a place of their own for containers on the data volume,
# outside the home: a subvolume only they can enter, in no snapshot and no
# backup. Podman keeps images, containers and its own database there. Named
# volumes and secrets are in the home, reached from the place by two links.

PLACES=$DATA/containers

# Make a person's place, or put one that exists in order. The folders and
# links inside are made as the person, so root writes nothing where they can.
make_place() {
  local name=$1 place=$PLACES/$1
  install -d -m 755 "$PLACES"
  [ -d "$place" ] || btrfs subvolume create "$place" >/dev/null
  chown "$name:$(id -gn "$name")" "$place"
  chmod 700 "$place"
  runuser -u "$name" -- /bin/sh /opt/team-box/containers/place.sh
}

# After a home was swapped for another: have Podman forget, the next time
# the person's systemd starts, each volume whose folder the home in place
# does not hold.
check_volumes() {
  [ -d "$PLACES/$1" ] || return 0
  runuser -u "$1" -- touch "$PLACES/$1/check-volumes"
}

# Whether the two links from a person's place lead into their home.
place_in_order() {
  local name=$1 kind
  for kind in volumes secrets; do
    [ "$(readlink "$PLACES/$name/storage/$kind" 2>/dev/null)" = "/home/$name/.local/share/containers/$kind" ] || return 1
    [ -d "$HOMES/$name/.local/share/containers/$kind" ] || return 1
  done
}

# How many containers a person has running, by the kernel's own groups, so
# no command of Podman's is run as them.
containers_running() {
  local uid
  uid=$(id -u "$1")
  # No such folder when nothing of theirs runs: a locked user's, for one.
  { find "/sys/fs/cgroup/user.slice/user-$uid.slice/user@$uid.service" -type d \
    \( -name 'libpod-payload-*' -o -regex '.*/libpod-[0-9a-f]+\.scope' \) 2>/dev/null || true; } | wc -l
}

# ------------------------------------------------------------------- quotas
#
# A person's quota is one limit over their home and their place for
# containers together: a group, numbered by their user number, that both
# subvolumes are members of. A home made again by a restore is a new
# subvolume and joins the group again; the home it replaced leaves it, so
# what is kept aside does not count against its owner.

quota_group() {
  echo "1/$(id -u "$1")"
}

# The id btrfs knows a subvolume by.
subvolume_id() {
  btrfs inspect-internal rootid "$1"
}

# Put a person's home and place in their group, making the group first.
# Anything else of theirs still in the group, such as a home kept aside,
# leaves it.
join_quota_group() {
  local name=$1 group member wanted=" "
  group=$(quota_group "$name")
  btrfs qgroup show "$DATA" | awk -v g="$group" '$1 == g { found = 1 } END { exit !found }' ||
    btrfs qgroup create "$group" "$DATA"
  for member in "$HOMES/$name" "$PLACES/$name"; do
    [ -d "$member" ] || continue
    wanted+="0/$(subvolume_id "$member") "
  done
  for member in $(btrfs qgroup show -c "$DATA" | awk -v g="$group" '$1 == g { gsub(",", " ", $4); print $4 }'); do
    [[ "$member" == 0/* ]] || continue
    [[ "$wanted" == *" $member "* ]] || btrfs qgroup remove "$member" "$group" "$DATA"
  done
  for member in $wanted; do
    btrfs qgroup show -p "$DATA" | awk -v m="$member" -v g="$group" '$1 == m && index("," $4 ",", "," g ",") { found = 1 } END { exit !found }' ||
      btrfs qgroup assign "$member" "$group" "$DATA" >/dev/null
  done
}

# Whether a person's home and place are both in their group, and nothing
# else of theirs is.
quota_group_whole() {
  local name=$1 members
  members=$(btrfs qgroup show -c "$DATA" | awk -v g="$(quota_group "$name")" '$1 == g { print $4 }' | tr ',' '\n' | sort | tr '\n' ' ')
  [ "$members" = "$(printf '%s\n' "0/$(subvolume_id "$HOMES/$name")" "0/$(subvolume_id "$PLACES/$name")" | sort | tr '\n' ' ')" ]
}

quota_of() {
  awk -v u="$1" '$1 == u { print $2 }' "$STATE/quotas"
}

# Record a user's quota and apply it to their group. "none" means no limit.
set_quota() {
  local name=$1 size=$2
  valid_quota "$size" || die "a quota is a number followed by K, M, G or T, such as 20G, or the word none"
  grep -v "^$name " "$STATE/quotas" > "$STATE/quotas.new" || true
  echo "$name $size" >> "$STATE/quotas.new"
  mv "$STATE/quotas.new" "$STATE/quotas"
  join_quota_group "$name"
  btrfs qgroup limit "$size" "$(quota_group "$name")" "$DATA"
}

# Give every user their recorded quota again. A home that was recreated is a
# new subvolume, outside its owner's group until it is put there.
apply_quotas() {
  local name size
  while read -r name size; do
    [ -d "$HOMES/$name" ] || continue
    join_quota_group "$name"
    btrfs qgroup limit "$size" "$(quota_group "$name")" "$DATA"
  done < "$STATE/quotas"
}

# ------------------------------------------------------------------- invites
#
# A pending invite is a file in $INVITES named after the user, holding its
# deadline in seconds since 1970. Every change to invites happens under one
# lock.

INVITES=$STATE/invites
INVITES_LOST=$STATE/invites-lost
INVITED_GROUP=team-box-invited
INVITE_SECONDS=86400

lock_invites() {
  exec 8> /run/team-box-invites.lock
  flock 8
}

invite_pending() {
  [ -f "$INVITES/$1" ]
}

invite_deadline() {
  cat "$INVITES/$1"
}

show_time() {
  date -u -d "@$1" '+%Y-%m-%d %H:%M UTC'
}

# While a user's invite is pending, they are in the group team-box-invited,
# and the fixed sshd rule for that group (etc/sshd-invites.conf) accepts a
# password and runs the enrol program in place of a shell, with no forwarding
# of any kind. sshd reads group membership at every sign-in, so it never has
# to reload. Membership is made to match the invite files, never the reverse.
sync_invites() {
  local name file
  install -d -m 700 "$INVITES"
  getent group "$INVITED_GROUP" >/dev/null || groupadd --system "$INVITED_GROUP"
  for name in $(getent group "$INVITED_GROUP" | cut -d: -f4 | tr , ' '); do
    invite_pending "$name" || gpasswd -d "$name" "$INVITED_GROUP" >/dev/null
  done
  for file in "$INVITES"/*; do
    [ -f "$file" ] || continue
    name=$(basename "$file")
    valid_username "$name" && id -u "$name" >/dev/null 2>&1 || continue
    id -nG "$name" | tr ' ' '\n' | grep -qx "$INVITED_GROUP" || gpasswd -a "$name" "$INVITED_GROUP" >/dev/null
  done
}

# Remove every key of a user. It runs as the user, so a link they made in
# their home cannot point root at a file elsewhere.
clear_keys() {
  local name=$1
  runuser -u "$name" -- rm -f "$HOMES/$name/.ssh/authorized_keys"
}

# Make a user's password unusable, and drop its hash.
lock_password() {
  usermod -p '!' "$1"
}

end_sessions() {
  loginctl terminate-user "$1" 2>/dev/null || true
  pkill -KILL -u "$1" 2>/dev/null || true
}

forget_lost_invite() {
  [ -f "$INVITES_LOST" ] || return 0
  grep -vx "$1" "$INVITES_LOST" > "$INVITES_LOST.new" || true
  mv "$INVITES_LOST.new" "$INVITES_LOST"
}

# Start an invite: a new password and a new clock. Prints what the admin sends.
start_invite() {
  local name=$1 password deadline fingerprint
  password=$(pwgen -s -B 16 1)
  deadline=$(($(date -u +%s) + INVITE_SECONDS))
  install -d -m 700 "$INVITES"
  echo "$deadline" > "$INVITES/$name"
  sync_invites
  echo "$name:$password" | chpasswd
  forget_lost_invite "$name"
  fingerprint=$(ssh-keygen -l -f /etc/ssh/ssh_host_ed25519_key.pub | awk '{ print $2 }')
  echo "password: $password"
  echo "expires: $(show_time "$deadline")"
  echo "fingerprint: $fingerprint"
}

# End an invite that was not finished: no password, no session, and no key,
# since a key enrolled but never proven must not become a login.
expire_invite() {
  local name=$1
  lock_password "$name"
  end_sessions "$name"
  clear_keys "$name"
  rm -f "$INVITES/$name"
  sync_invites
}

# Link the user skills into a home, where each kind of agent looks for them.
# One copy is held by the system, so a later version reaches everyone at once.
# It runs as the user, so a link they made in their home cannot point root at
# a folder elsewhere: a restore of the box links the skills again, into homes
# that hold whatever their owners left there.
link_skills() {
  local name=$1 home=$HOMES/$1 dir skill
  for dir in .agents .claude; do
    runuser -u "$name" -- mkdir -p "$home/$dir/skills" || continue
    for skill in "$SKILLS"/*/; do
      skill=$(basename "$skill")
      runuser -u "$name" -- ln -sfn "$SKILLS/$skill" "$home/$dir/skills/$skill" || true
    done
  done
}

# What a new home starts with: the file an agent started there reads first,
# and a link to it where Gemini and Antigravity look. Written once; from then
# on it is the person's own. Only for a home nobody has signed in to yet,
# since it writes as root.
start_home() {
  local name=$1 home=$HOMES/$1
  sed "s/<user>/$name/g" "$TEAM_FILES/home/AGENTS.md" > "$home/AGENTS.md"
  mkdir -p "$home/.gemini"
  ln -s ../AGENTS.md "$home/.gemini/AGENTS.md"
}

# ---------------------------------------------------------------- the team
#
# One folder everyone on the box shares, a subvolume of its own mounted at
# /srv/team. It belongs to a system account nobody can sign in as, and to
# that account's group, which every person is in.

# Run a command as the account that owns the team folder, so root writes
# nothing where the team can write.
as_team() {
  runuser -u "$TEAM_NAME" -- env HOME="$TEAM_DIR" "$@"
}

# Make the account and its group. A restore passes the numbers they had, so
# the files it brings back still belong to them.
make_team_account() {
  local uid=${1:-} gid=${2:-} number=()
  if ! getent group "$TEAM_NAME" >/dev/null; then
    [ -z "$gid" ] || getent group "$gid" >/dev/null || number=(--gid "$gid")
    groupadd --system "${number[@]}" "$TEAM_NAME"
  fi
  if ! getent passwd "$TEAM_NAME" >/dev/null; then
    number=()
    [ -z "$uid" ] || getent passwd "$uid" >/dev/null || number=(--uid "$uid")
    useradd --system "${number[@]}" --gid "$TEAM_NAME" --home-dir "$TEAM_DIR" --no-create-home \
      --shell /usr/sbin/nologin "$TEAM_NAME"
  fi
}

# The folder is the team's and nobody else's. New folders inside take the
# group from it, and the default ACL keeps what one person makes writable by
# the rest, whatever their umask. Git is told the folder and the repositories
# under it are safe though another user owns them.
team_permissions() {
  local dir
  chown "$TEAM_NAME:$TEAM_NAME" "$TEAM_DIR"
  chmod 2770 "$TEAM_DIR"
  setfacl -d -m g::rwx,o::- "$TEAM_DIR"
  for dir in "$TEAM_DIR" "$TEAM_DIR/repos/*"; do
    git config --file /etc/gitconfig --get-all safe.directory 2>/dev/null | grep -qxF "$dir" ||
      git config --file /etc/gitconfig --add safe.directory "$dir"
  done
}

# Start the folder from the files this repo carries. Done once, when the box
# is built; from then on the folder is the team's own.
seed_team() {
  as_team git init --quiet --shared=group -b main "$TEAM_DIR"
  as_team cp -rT "$TEAM_FILES/seed" "$TEAM_DIR"
  as_team chmod -R g+rwX "$TEAM_DIR"
  as_team git -C "$TEAM_DIR" add -A
  as_team git -C "$TEAM_DIR" -c user.name=team-box -c user.email=team-box@localhost \
    commit --quiet -m "Start the team folder"
}
