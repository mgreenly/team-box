# Move to another size

Moves the box to another instance type: more or less memory and cores. The machine stops and starts again; the address, the data volume, the users, their homes, their snapshots and the backups all stay. It takes about five minutes, during which the box is unreachable.

Do it when [status.md](status.md) shows the box is too small, and the pool's memory stays full or people are often ended at their maximum, or when it shows the box is much bigger than it needs to be.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## 1. Choose the new size

Give the admin the sizing rule and the list of machines from step 4 of [setup.md](setup.md), with what status has shown. The new type must be of the same kind as the old: a box cannot move between ARM and Intel.

## 2. The figures

Each of the four figures from setup either follows the machine or was set by the admin:

- **One that follows the machine** is worked out again for the new size, as setup would.
- **One the admin set** stays as set. If it is outside what the new machine allows, the script stops and names the range; ask the admin for a new figure, or for `recommended` to have it follow the machine from now on.

To change a figure at the same time, pass it as at setup: `--swap GB`, `--user-swap GB`, `--user-memory GB`, `--user-cores N`, each a number or `recommended`. The swap area changes size only with a move; to change it alone, give the type the box already has, which restarts the box.

## 3. Show the plan

```sh
scripts/resize --profile NAME --instance-type TYPE
```

It changes nothing. Show the admin all of what it prints: how the new machine divides, the figures, what happens to the swap disk, and the rough monthly cost against today's.

Tell the admin that the box stops for about five minutes: everyone on it is cut off, and programs left running are ended. Agree on a time with the people who use it. Ask for a go-ahead.

## 4. Move

Run the same command with `--yes` added. It records the figures on the box, stops the machine, changes its type, grows the swap disk if it must, starts it again and waits until it is back. Then it prints how the new machine divides, as the box measures it.

A disk cannot shrink. On a move to a smaller machine the swap disk keeps its size and the box uses only the part it needs; it costs about $0.08 for each GB a month. AWS lets a disk grow only once every six hours, so a second move that grows the swap disk within six hours fails; the box is then put back as it was, and the move can be tried again later.

## 5. Check

```sh
scripts/status --profile NAME
```

The users and their backups are as before, and the size is the new one.

## When it fails

Its message says what happened. If AWS could not change the machine, it puts it back as it was, and the box runs as before at its old size.
