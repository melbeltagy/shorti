# git: `g`, `gg` helpers

- **`g`** is an alias for `git`, nothing more: `g status`, `g rebase -i` and `g push` are the git commands themselves.
- **`gg`** fetches with `--prune`, then deletes local branches whose upstream is gone, after listing them and asking.

Run `gg help` for usage.

Worth knowing:

- `gg` is not named `g prune` or `g clean`: those would read as `git prune` (unreachable objects) and `git clean` (untracked files).
- A branch counts as gone when `git branch -vv` shows `[gone]`: it had an upstream and the remote deleted it. Branches that never had an upstream are untouched.
- It deletes with `-D`. A squash- or rebase-merged branch never looks merged to git, so `-d` would refuse nearly all of them. Unpushed commits on a gone branch are lost with it.
- The checked-out branch is skipped, since git refuses to delete it. Switch away and run `gg` again.
- Short git subcommands belong in `~/.gitconfig` aliases, which `g` picks up for free, e.g. `git config --global alias.l 'log --oneline -20'` makes `g l` work.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites).
