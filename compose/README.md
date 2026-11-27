# compose: `dc` helper

Thin wrappers around `docker compose` with a shared, pattern-friendly arg style for profiles and services.

- Subcommands: `ls`, `ps`, `up`, `stop`, `down`, `pull`, `build`, `logs`, `tail`
- Args prefixed with `:` are **profile-name regex patterns** (e.g. `:dev`)
- Other args are **service-name regex patterns**
- Multiple patterns are OR'd via `|`
- In `dc ls`, a pattern also matches a service's profiles, so `dc ls dev` lists the services `dev` enables
- `dc ls` shows variable names, never values: each `.env` entry and each `${VAR}` the file uses, with where its value comes from (`environment` beats `.env`, which beats the file's default). Volumes, networks, configs and secrets appear only when a service uses them, since compose drops unused ones. `network_mode` shows as `mode:<value>`
- In `dc ls`, `stopped` is a service whose containers all exited, unlike `not running` (no container). `orphan` is a volume or network this project created that the file no longer declares: `dc down -v` won't remove it, `dv rm` / `dn rm` will

`dc down` passes `-v`, which deletes the project's volumes and their data, so it asks first. Use `dc stop` to keep them.

A compose file that fails to load (a `${VAR:?}` variable that isn't set, bad YAML, no file at all) stops `dc ls` and any pattern lookup with compose's own error, instead of showing empty lists. `${VAR:?msg}` sets no default: the text after `:?` is the error. Copy `.env.example` to `.env` when a project ships one.

Run `dc help` for the full command list with examples.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to `dc`:

- The `compose` plugin for `docker`
- A `docker-compose.yml` / `compose.yaml` in the directory where you run the command(s)
