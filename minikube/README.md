# minikube: `mk` helper

Dispatcher over `minikube` for the local cluster, plus `update` for the binary itself. `k` still drives whatever runs inside the cluster.

- Subcommands: `up`, `kup`, `down`, `status`, `ls`, `ip`, `dash`, `ssh`, `addons`, `ver`, `kver`, `update`, `rm`
- Two version pairs: `ver`/`update` for the minikube binary, `kver`/`kup` for Kubernetes inside the cluster
- Every subcommand forwards its extra args to the underlying `minikube` call, except `ver`, `kver`, `update` and `rm`

Run `mk help` for the full command list with examples.

Worth knowing:

- `mk update` resolves the version from `minikube update-check`, downloads that exact release into a temp dir, checks it against the release's published SHA-256, installs it over the binary `minikube` currently resolves to, and deletes the download. Nothing lands in the working directory.
- It refuses to touch a binary under `/usr/bin` or `/snap`: those belong to apt or snapd, and overwriting one leaves the package database pointing at a version that is gone.
- `sudo` is asked for only when the target directory isn't writable, so a `~/bin` install updates without root.
- `mk ver` is the read-only half: current next to latest, no download.
- `mk kup [version]` is `minikube start --kubernetes-version=`, defaulting to `stable`. Re-running it with a higher version upgrades the cluster in place; minikube asks you to delete the profile before going backwards.
- `mk kver` reads the version from the profile's own `config.json`, and `stable`/`latest` from what this binary has compiled in, so it works offline and on a stopped cluster. It reports what the profile is configured for, which is what it will run once started.
- `mk down` stops the cluster and keeps its disk; `mk rm` deletes a profile (the active one by default) and its data, after confirming.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to `mk`:

- `minikube`, and a driver it can use (`docker`, `kvm2`, ...)
- `curl` for `mk update`, and a Linux amd64 or arm64 host: those are the only release binaries it fetches
