# The AWS side

Rules for what is built in the AWS account, with their reasons.

- **The image is looked up, never a hard-coded id**: Debian's own public parameter for the current Debian 13 image. *Why:* image ids differ by region and go stale.
- **The machine gets its own network.** *Why:* nothing may depend on what the account already has.
- **The address is an Elastic IP on a network interface that outlives the machine.** *Why:* the address survives a rebuild, and the machine has it from the first moment of boot instead of changing address mid-setup.
- **The bucket is private and versioned, with no Object Lock, and hidden versions are removed after 30 days.** *Why:* versioning makes deletes recoverable; Object Lock would make a complete teardown impossible.
- **The box's role may read, write and delete objects in the backup repository, may not delete object versions, and can do nothing else.** *Why:* a delete from the box, by mistake or by an intruder, only hides data, which stays recoverable for the 30 days.
- **The backup password is generated at setup, kept in Secrets Manager, and printed once.** *Why:* whoever can sign in to the account can always recover the backups, and the admin has a copy that does not depend on the account.
- **The deployment's settings are in Parameter Store, with the version of the repo that built it.** *Why:* restore needs only the profile and the deployment name.
- **The data volume is encrypted.** Its speed, the volume's IOPS and throughput, is set in the template, so the box can be told it.
- **Swap is on its own encrypted disk**, created and destroyed with the machine, sized from setup's swap figure. *Why:* its own disk brings its own I/O allowance, so swap traffic does not compete with the homes or the system disk; EBS charges by size only. A disk can grow but never shrink, so a move to a smaller machine keeps the disk and uses part of it.
- **The instance type is set on the instance, not in its launch template.** *Why:* a new type then stops and starts the same machine, with its disks; a new launch template would replace the machine.
- **The settings hold the instance type and the swap disk's size as they are now**, updated by every move. *Why:* a restore must build the size the box last had. The four figures in the settings are those setup was given; the figures in force live on the box and in its backups.
- **The DNS record is created only when the account holds a public zone the name falls under, with a TTL of 900 seconds at the zone's apex and 60 on a subdomain.** *Why:* the box never edits a zone it does not own; an apex changes rarely, and a short TTL on a box's name lets a rebuild under that name be found within a minute.
