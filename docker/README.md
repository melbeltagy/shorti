# docker: `d`, `di`, `dv`, `dn`, `dsys` helpers

Tighter shortcuts over `docker container`, `docker image`, `docker volume`, `docker network` and `docker system`. `d`, `di`, `dv` and `dn` share the same pattern-filter style (positional regex args OR'd via `|`); `dsys` passes its flags to docker. Run `<tool> help` for the full command list with examples.

A pattern matches anywhere in the row `ls` prints (network, state, driver, tag...), and every command acting on items selects the same rows, so preview with `ls` before `rm`. `d lsp` matches its own rows instead, which makes ports searchable. Short patterns like `1` hit dates and IDs too. To narrow one, anchor it: `^3f2a` matches an ID prefix, and `'^[^ ]+ +web '` matches exactly `web` in the second column (the name for `d` and `dn`, the repository for `di`, the volume for `dv`). Commands that need a single target (`d bash`, `sh`, `tail`, `cp`, and the network in `dn conn`/`disc`) refuse when the pattern matches several and list them.

On a terminal, rows are colored: containers by state (green running, red exited, yellow in between); images, volumes and networks by their CONTAINERS count (green used, red unused, so red is what `prune` would remove, except Docker's predefined networks).

The `d`, `di`, `dv` and `dn` `prune` commands list exactly what they will remove, ask once, then remove those items rather than calling `docker <type> prune`. Two differ from Docker's defaults:

- `dv prune` removes named volumes too. Since Docker 23, `docker volume prune` removes only anonymous ones unless given `--all`.
- `di prune` removes every image no container uses, tagged ones included (like `docker image prune -a`), not only dangling ones.

A volume, network or image used by a stopped container still counts as used: run `d prune` first (`dv who` and `di who` show which). `di who` matches by exact image ID, so a container of an image built `FROM` another doesn't count for the base image.

- **`d`** containers: `ls`, `lsp`, `mnt`, `bash`, `sh`, `cp`, `tail`, `logs`, `rm`, `start`, `stop`, `restart`, `info`, `stats`, `top`, `pid`, `prune`
- **`di`** images: `ls`, `pull`, `rm`, `info`, `who`, `hist`, `build`, `prune`
- **`dv`** volumes: `ls`, `rm`, `info`, `who`, `prune`
- **`dn`** networks: `ls`, `info`, `rm`, `mk`, `conn`, `disc`, `prune`
- **`dsys`** system: `df`, `info`, `events`, `prune`, `store` [sudo] (named so it doesn't clash with the disk-space `ds` in `shell/`)

`dsys prune` is the one-shot alternative: it removes everything unused without listing it first, running `docker system prune -a` then `docker volume prune -a`. Containers go first, so volumes held only by stopped containers go too. The separate volume step is needed because `docker system prune --volumes` keeps named volumes since Docker 23. Docker's own prompt is skipped (it exits 0 on "N"), so `dsys` asks once itself.

`dsys store` needs root. Docker reports only the active image store (containerd, the default for new installs since Docker 29, or the classic `overlay2` driver), so it measures both with `du`. A store is `leftover` only when it still holds layers or snapshots, since an empty one keeps megabytes of metadata. The containerd size is all of `/var/lib/containerd`, which other containerd clients (k8s, nerdctl) and Docker's build cache share. An upgrade or reinstall can switch stores, which makes images and containers seem gone and leaves their disk space hidden; setting `features.containerd-snapshotter` explicitly in `/etc/docker/daemon.json` pins the choice.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Nothing beyond those is specific to these helpers.
