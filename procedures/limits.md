# See or change the limits

Shows how the machine divides between the system and the people on it, or changes the most memory, swap or cores one person can have. A change takes effect at once, for everyone, with no restart.

Every script here takes `--profile NAME`, plus `--region NAME` if the profile names none and `--deployment NAME` if the box is not called `team-box`. Add `--ssh-key FILE` when the admin's private SSH key is not in `~/.ssh/`. If the profile does not work, see [getting-ready.md](getting-ready.md). `--profile`, `--region` and `--deployment` can be left out once this checkout remembers them: see [getting-ready.md](getting-ready.md#what-this-checkout-remembers).

## See them

```sh
scripts/limits --profile NAME
```

It changes nothing. It prints how the machine divides, and each figure with whether the admin set it or it follows the machine, its recommendation and its range.

## Change them

First look at [status.md](status.md), whose figures for each person are what to tune from, and agree the change with the admin. Then pass the new figures:

```sh
scripts/limits --profile NAME --user-memory 4
```

- `--user-memory GB`: the most memory one person can have.
- `--user-swap GB`: the most swap one person can have.
- `--user-cores N`: the most cores one person can have, such as `1` or `0.5`.

Each takes a number, or `recommended` to have it follow the machine's size again. A figure outside its range is refused, with the range named. Show the admin what it prints.

The size of the swap area, and the machine itself, change only with a move: [resize.md](resize.md).
