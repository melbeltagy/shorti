# shorti <!-- omit in toc -->

Terser shell shortcuts for the tools you use daily: Docker, Docker Compose, Kubernetes, minikube, LXD, Gradle, git, apt and snap, one folder per tool.

> [!NOTE]
> Every shorti command is a thin shortcut on top of an existing CLI (`docker`, `kubectl`, `lxc`, `git`, `apt`, `snap`, ...). The goal is to type less, not to replace those tools. If you need a flag or behavior that isn't wrapped, drop down to the underlying command.

## Table of Contents <!-- omit in toc -->

- [What's included](#whats-included)
- [Prerequisites](#prerequisites)
- [Setup](#setup)
- [Uninstall](#uninstall)
- [License](#license)

## What's included

- [`compose/`](compose/README.md): `dc` wrapper over `docker compose`
- [`docker/`](docker/README.md): `d` (containers), `di` (images), `dv` (volumes), `dn` (networks), `dsys` (system: df, info, events, prune, store)
- [`git/`](git/README.md): `g` (alias for `git`), `gg` (delete local branches whose upstream is gone)
- [`gradle/`](gradle/README.md): `gw` (alias for the project's `./gradlew`), `gwu` (update Gradle and the wrapper)
- [`k8s/`](k8s/README.md): `k` wrapper over `kubectl`
- [`minikube/`](minikube/README.md): `mk` wrapper over `minikube`, including updating the binary itself
- [`oh-my-posh/`](oh-my-posh/README.md): prompt theme, loaded when `oh-my-posh` is installed
- [`lxd/`](lxd/README.md): `lx` (containers), `lxi` (images), `lxv` (volumes), `lxn` (networks), `lxp` (storage pools) over `lxc`
- [`shell/`](shell/README.md): `sn` (snap: refresh, orphan report, cleanup), `ds` (disk space: usage and cleanup), `pkgup` (apt, snap and Claude Code update), plus a few aliases
- [`lib/`](lib/helpers.bash): shared helpers the commands build on, nothing to type

Each helper accepts `help` as its first arg (e.g. `d help`, `k help`) and prints its own command list with examples. Run `shorti` to see all available helpers at a glance.

## Prerequisites

- Linux, bash 4.3+
- `column`, for the aligned tables
- The CLI each helper wraps, with access to whatever it talks to:
  - `docker`, with permission to reach the daemon
  - `kubectl`, configured against a cluster
  - `minikube`, with a driver available
  - `lxc`, with your user in the `lxd` group
  - `git`
  - `apt`, and optionally `snap`
- Extras specific to one helper: [compose](compose/README.md#prerequisites), [gradle](gradle/README.md#prerequisites), [minikube](minikube/README.md#prerequisites), [oh-my-posh](oh-my-posh/README.md#prerequisites), [shell](shell/README.md#prerequisites)

Names like `d`, `g`, `gg` and `o` are short and global, so an alias or function from your own dotfiles can override them (or the other way round). `type d` shows which one wins.

## Setup

> [!WARNING]
> Don't blindly pipe scripts from the internet. Before running the one-liner below, review [`install.bash`](install.bash) and [`setup/apply.bash`](setup/apply.bash) so you know what they do to your system. If you'd rather read everything first, use the **Manual clone** path.

### One-liner (convenience)

```bash
curl -fsSL https://raw.githubusercontent.com/melbeltagy/shorti/main/install.bash | bash
```

Clones to `~/shorti` and runs `apply.bash` for you. Override the location with:

```bash
SHORTI_DIR=~/custom/path bash -c "$(curl -fsSL https://raw.githubusercontent.com/melbeltagy/shorti/main/install.bash)"
```

### Manual clone (for the cautious)

```bash
git clone https://github.com/melbeltagy/shorti ~/shorti
~/shorti/setup/apply.bash
```

Both paths end in the same place. Clone wherever you like and `setup/apply.bash` figures out its own location. It writes a small marker block to `~/.bashrc` that sources every `<tool>/*.bash` file in the repo, replacing the block on every run, so re-running it after moving the clone repairs the path. It refuses to run on bash older than 4.3 or when your login shell isn't bash. Open a new terminal afterwards (or run `source ~/.bashrc`).

## Uninstall

```bash
~/shorti/setup/apply.bash --uninstall
```

Removes the block from `~/.bashrc` (keeping a copy as `~/.bashrc.shorti.bak`). Open a new terminal, then delete the clone.

## License

[MIT](LICENSE). Copyright (c) 2026 Mohamed Elbeltagy.
