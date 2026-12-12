# oh-my-posh: prompt theme

[`shorti.omp.json`](shorti.omp.json) is a two-line powerline prompt on the Dracula palette. The first line shows user and host, the shell level when nested, the full path, git branch and changes, the duration of commands over 2 seconds, and the time. The second shows the exit code of a failed command, then `❯`.

No command to type: [`oh-my-posh.bash`](oh-my-posh.bash) loads the theme in every new interactive shell, through the same `~/.bashrc` block as the other folders.

Worth knowing:

- It does nothing when `oh-my-posh` isn't on `PATH`, so the repo still loads on machines without it.
- It replaces any `PS1` set earlier in `~/.bashrc`. Remove other prompt setups (another `oh-my-posh init`, starship, a custom `PS1` block) so they don't fight over the prompt.
- The theme is found next to the loader, so moving the clone and re-running `setup/apply.bash` keeps it working.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to the theme:

- [oh-my-posh](https://ohmyposh.dev/docs/installation/linux)
- A [Nerd Font](https://www.nerdfonts.com/) set as the terminal font, for the powerline and git glyphs
