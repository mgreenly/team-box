# Restoring, moving and destroying

Rules for bringing back a home or a box, moving to another size, and destroying, with their reasons.

- **Restoring a user keeps the replaced home aside until the admin confirms.** *Why:* a restore to the wrong time can be undone.
- **Restoring a user brings back the whole home as it was, SSH keys included.** A key that stops working is fixed by inviting the user again. *Why:* keys are files in the home like any other, and how far back to go is the admin's choice.
- **Restoring the box ends every invite.** No password works on the restored box, an unproven key of a pending user is removed, and status names who must be invited again.
- **Restoring the box always restores from S3.** *Why:* it is the case that must work when everything else is gone.
- **Restoring the box restores the team folder too**, from its latest backup, and puts every person on the team again. A backup from before the box had a team folder holds none, and the folder starts new.
- **Restoring the box recreates only people**, the accounts numbered 1000 and up, with their groups and memberships, and the team folder's own account. It brings back the limits as they were at the last backup, on a machine of the size the box last had, and every person lingers again, which starts each service that was set to start, their database and their web server among them ([database.md](database.md), [web.md](web.md)). **A user who was locked stays locked**: their home comes back and nothing of theirs is started, from the list of locked users in the system backup ([access.md](access.md)). *Why:* system accounts belong to the fresh image and may differ between image versions.
- **Restoring the box puts the web certificate back, with its key and the Let's Encrypt account**, from the system backup, before the front door starts, so a rebuild under the same name asks for no new one ([web.md](web.md)).
- **Restoring the box brings back no browser's sign-in to its web pages.** The sign-in service starts with nobody signed in, and everyone signs in again ([web-sign-in.md](web-sign-in.md)). *Why:* what the service keeps is in no backup.
- **Restoring a user puts the restored home under its owner's quota, with their place for containers, and takes the replaced home out of it.** It also puts the place's links into the home in order, and has Podman forget the volumes the home in place does not hold ([containers.md](containers.md)). Undoing does the same for the home put back.
- **Restoring the box makes each person's place for containers again, empty**, with its links into the restored home, under their quota. Images are pulled or built again by whatever runs from a unit.
- **Restoring the box links the user skills into every home again.** *Why:* a home from the backup has links only to the skills the box had then.
- **Moving to another size keeps everything but what is in memory.** The machine stops and starts; the address, the disks, the users and the backups stay. The new type must be of the same kind, ARM or Intel, since the disk holds one kind's system.
- **Destroying the machine takes a last backup first**, and stops if it fails, unless told not to.
- **Destroying everything asks the admin to type the deployment name**, and ends by showing that nothing tagged with it remains.
- **Verify removes its test users everywhere**, the backups included. The one file it puts in the team folder is deleted, and stays in that folder's snapshots and backups until they age out.
