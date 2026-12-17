#!/bin/sh
# Put a person's place for containers in order. Run as that person: by root
# when the place is made, and by their own systemd each time it starts.
#
# The place is /data/containers/<username>, outside the home and in no
# snapshot or backup. Podman keeps everything there. Named volumes and
# secrets are data, so in the place they are two links into the home:
#
#   storage/volumes -> ~/.local/share/containers/volumes
#   storage/secrets -> ~/.local/share/containers/secrets
#
# Podman's settings cannot name a folder per person, which is why these are
# links. A link is made again when it is gone, when it leads nowhere, or
# when an empty folder stands in its place. A folder with something in it is
# left alone and said: it holds data that is in no backup, and moving it is
# the person's to do.
#
# With "start", for a person's systemd starting: Podman's notes of what is
# running are removed: the file that says it has looked since the computer
# started, the number of its helper program, and its locks. Nothing of the
# person's runs when their systemd starts, so the notes are stale if they are
# there at all; after their systemd was killed they are, and Podman refuses
# every command until they go. No command of Podman's is run here: this is
# before the person's systemd is up, and Podman would wait on it for ever.
#
# With "volumes", once their systemd is up: when a restore of the home left
# the file "check-volumes" in the place, Podman forgets each volume whose
# folder the home in place does not hold, so the next use of its name makes
# it new. The test is of the volume's own folder in the home, which the
# person can always see; what is inside may belong to a container's user.
# A volume whose folder is there is never touched.

name=$(id -un)
home=$(getent passwd "$name" | cut -d: -f6)
place=/data/containers/$name
[ -d "$place" ] && [ -n "$home" ] || exit 0
status=0

mkdir -p "$place/storage/tmp" "$place/scratch"
chmod 700 "$place/storage" "$place/scratch"
for kind in volumes secrets; do
  kept=$home/.local/share/containers/$kind
  link=$place/storage/$kind
  mkdir -p "$kept"
  chmod 700 "$kept"
  if [ -L "$link" ]; then
    [ "$(readlink "$link")" = "$kept" ] || ln -sfn "$kept" "$link"
  elif [ -d "$link" ]; then
    if rmdir "$link" 2>/dev/null; then
      ln -s "$kept" "$link"
    else
      echo "team-box: $link is a folder with something in it, where a link into the home belongs; what it holds is in no backup" >&2
      status=1
    fi
  else
    ln -s "$kept" "$link"
  fi
done

if [ "${1:-}" = start ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  rm -f "$XDG_RUNTIME_DIR/libpod/tmp/alive" "$XDG_RUNTIME_DIR/libpod/tmp/pause.pid" "/dev/shm/libpod_rootless_lock_$(id -u)"
fi

if [ "${1:-}" = volumes ] && [ -e "$place/check-volumes" ]; then
  if [ -e "$place/storage/db.sql" ]; then
    podman volume ls --format '{{.Name}}' 2>/dev/null |
      while read -r volume; do
        [ -e "$home/.local/share/containers/volumes/$volume" ] || [ -L "$home/.local/share/containers/volumes/$volume" ] ||
          podman volume rm --force "$volume" >/dev/null 2>&1 || true
      done
  fi
  rm -f "$place/check-volumes"
fi
exit $status
