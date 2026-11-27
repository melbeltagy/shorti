# k8s: `k` helper

Single-letter dispatcher over `kubectl` for the verbs you reach for most often.

- Subcommands: `get`, `ls`, `desc`, `del`, `logs` (with `-f`), `exec`, `bash`, `sh`, `events`, `top`, `restart`, `apply`, `cp`, `edit`, `pf`, `ctx`, `ns`, `types`
- Every command works in the current namespace (`k ns` prints it, `k ns <name>` switches); the listing commands `get`, `ls`, `events` and `top` take `-A` for all namespaces.

Run `k help` for the full command list with examples. `k ls help`, `k ns help` and `k ctx help` have their own sub-help.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to `k`:

- A kubectl context pointing at a reachable cluster
