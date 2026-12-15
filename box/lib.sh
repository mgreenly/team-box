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
SKILL=/opt/team-box/skill/team-box

# DEPLOYMENT, DEFAULT_QUOTA, VERSION, DATA_DEVICE, DATA_IOPS, DATA_THROUGHPUT,
# SWAP_DEVICE
# shellcheck disable=SC1091
. "$STATE/config"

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
  [[ "$1" =~ ^[a-z][a-z0-9-]{0,30}$ ]]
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
  } > /etc/btrbk/btrbk.conf
}

# The folder that holds one user's snapshots: readable by that user only.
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

# The newest snapshot of a user's home, or nothing.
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

quota_of() {
  awk -v u="$1" '$1 == u { print $2 }' "$STATE/quotas"
}

# Record a user's quota and apply it to their home. "none" means no limit.
set_quota() {
  local name=$1 size=$2
  valid_quota "$size" || die "a quota is a number followed by K, M, G or T, such as 20G, or the word none"
  grep -v "^$name " "$STATE/quotas" > "$STATE/quotas.new" || true
  echo "$name $size" >> "$STATE/quotas.new"
  mv "$STATE/quotas.new" "$STATE/quotas"
  btrfs qgroup limit "$size" "$HOMES/$name"
}

# Give every user their recorded quota again. A home that was recreated is a
# new subvolume and starts without one.
apply_quotas() {
  local name size
  while read -r name size; do
    [ -d "$HOMES/$name" ] || continue
    btrfs qgroup limit "$size" "$HOMES/$name"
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

# Link the user skill into a home. One copy is held by the system, so a later
# version reaches everyone at once.
link_skill() {
  local name=$1 home=$HOMES/$1
  mkdir -p "$home/.agents/skills"
  ln -sfn "$SKILL" "$home/.agents/skills/team-box"
  chown -h "$name:$(id -gn "$name")" "$home/.agents" "$home/.agents/skills" "$home/.agents/skills/team-box"
}
