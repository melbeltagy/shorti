# lxd: `lx`, `lxi`, `lxv`, `lxn`, `lxp` helpers

Short wrappers around `lxc` for everyday LXD ops. `lx`, `lxi`, `lxn` and `lxp` work like the docker helpers: positional regex patterns OR'd via `|`, matched against the row `ls` prints, so preview with `ls` before `rm`. `lxv` takes pool and volume names instead, because LXD volumes are scoped to a pool.

- **`lx`** containers: `ls`, `bash`, `sh`, `cp`, `rm`, `start`, `stop`, `snap` (`new`, `ls`, `restore`, `rm`)
- **`lxi`** images (`lxc image`): `ls`, `info`, `rm`, `pull`
- **`lxv`** storage volumes (`lxc storage volume`): `ls`, `info`, `rm`
- **`lxn`** networks (`lxc network`): `ls`, `info`, `rm`, `mk`, `leases`, `conn`, `disc`
- **`lxp`** storage pools (`lxc storage`): `ls`, `info`, `mk`, `rm`

Run `<tool> help` for the full command list with examples (e.g. `lx help`, `lx cp help`, `lx snap help`).

Worth knowing:

- A pattern matches anywhere in the row, IP addresses and state included: `10` hits every container on a `10.x` address. Anchor with `^web` to match from the start of the row, which is the name for `lx`, `lxn` and `lxp` (the fingerprint for `lxi`).
- Commands that need one target (`bash`, `sh`, `cp`, `snap`, the network in `lxn conn`/`disc`/`leases`) refuse when the pattern matches several, and list them.
- `lx rm` runs a plain `lxc delete`, so a running container is refused: stop it first.
- There is no ports helper: LXD containers get their own IP on a bridge, so `lx ls` already shows IPv4/IPv6.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to these helpers:

- Your user in the `lxd` group, so `lxc` reaches the daemon without sudo
