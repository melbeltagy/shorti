# Docker system management function

# Fixed-width rows because the stream never ends, so `column -t` can't align it.
# A caller's own --format goes to docker untouched.
_dsys_events() {
  if [[ " $* " == *" --format"* ]]; then
    docker system events "$@"
    return
  fi
  local fmt='{{.Time}}{{"\t"}}{{.Type}}{{"\t"}}{{.Action}}{{"\t"}}{{.Actor.ID}}{{"\t"}}{{.Actor.Attributes.name}}'
  printf '%-19s  %-9s  %-16s  %-12s  %s\n' TIME TYPE ACTION ID NAME
  docker system events --format "$fmt" "$@" | while IFS=$'\t' read -r t type action id name; do
    # Volumes carry no name attribute; their ID is the name, not a hash.
    if [ "$name" = "<no value>" ]; then name=$id; id=-; fi
    printf '%(%F %T)T  %-9s  %-16s  %-12s  %s\n' "$t" "$type" "${action%%:*}" "${id:0:12}" "$name"
  done
}

# Docker's prompt exits 0 on "N", so we ask ourselves and force both prunes.
# `docker system prune --volumes` keeps named volumes, hence the separate volume prune.
_dsys_prune() {
  if [ $# -gt 0 ]; then
    echo "Unknown argument: $1" >&2; echo "" >&2; _dsys_help >&2; return 1
  fi
  _shorti_print "Removes all unused containers, networks, images, build cache and volumes"
  _shorti_confirm || return 0
  docker system prune -a -f || return $?
  docker volume prune -a -f
}

# Docker reports only the active image store, so both are measured by their directories.
# The containerd store lives in containerd's own root, not Docker's.
_dsys_store_dirs() {
  case "$2" in
    containerd) echo /var/lib/containerd ;;
    classic)    echo "$1/overlay2"; echo "$1/image" ;;
  esac
}

# Whether a store holds images or containers. Size can't tell: an empty store still keeps
# megabytes of metadata. Classic layers are overlay2/ entries besides its l/ link folder.
_dsys_store_has_data() {
  local dir
  case "$2" in
    classic)    dir="$1/overlay2" ;;
    containerd) dir=/var/lib/containerd/io.containerd.snapshotter.v1.overlayfs/snapshots ;;
  esac
  sudo find "$dir" -mindepth 1 -maxdepth 1 ! -name l -print -quit 2>/dev/null | grep -q .
}

_dsys_active_store() {
  if docker info --format '{{json .DriverStatus}}' | grep -q 'io.containerd.snapshotter'; then
    echo containerd
  else
    echo classic
  fi
}

# Disk use (as `du -sh` shows it, not apparent size) under a store's directories; missing ones count as 0.
_dsys_store_bytes() {
  local dirs
  mapfile -t dirs < <(_dsys_store_dirs "$1" "$2")
  sudo du -sc --block-size=1 "${dirs[@]}" 2>/dev/null | tail -n 1 | cut -f1
}

_dsys_store_rows() {
  local root active store state bytes
  root=$(docker info --format '{{.DockerRootDir}}') || return 1
  active=$(_dsys_active_store)
  for store in containerd classic; do
    bytes=$(_dsys_store_bytes "$root" "$store")
    [ -n "$bytes" ] || return 1
    state=inactive
    if [ "$store" = "$active" ]; then
      state=active
    elif _dsys_store_has_data "$root" "$store"; then
      state=leftover
    fi
    printf '%s\t%s\t%s\n' "$store" "$state" "$(numfmt --to=iec "$bytes")"
  done
}

# Green active, yellow leftover. Skipped when piped.
_dsys_color_store() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} $2 == "active" {print "\033[32m" $0 "\033[0m"; next} $2 == "leftover" {print "\033[33m" $0 "\033[0m"; next} 1'
}

_dsys_store() {
  if [ $# -gt 0 ]; then
    echo "Unknown argument: $1" >&2; echo "" >&2; _dsys_help >&2; return 1
  fi
  sudo -v || return 1
  local rows
  rows=$(_dsys_store_rows) || return 1
  { printf 'STORE\tSTATE\tSIZE\n'; echo "$rows"; } | column -t -s $'\t' | _dsys_color_store
  if grep -q $'\tleftover\t' <<< "$rows"; then echo "To reclaim it, see 'dsys help'."; fi
}

_dsys_help() {
  cat <<'EOF'
Usage: dsys <command> [docker flags ...]

  Extra flags go straight to `docker system <command>`, except for prune.

Commands:
  df     [-v]             Show disk used by images, containers, volumes and build cache
  info   [--format ...]   Show daemon and host details (version, storage driver, counts)
  events [--since ...]    Stream daemon events as a table (Ctrl-C to stop; --format for docker's own)
  prune                   Remove every unused container, network, image, volume and build cache (asks first)
  store                   Show disk used by both image stores, flag data left in the inactive one   [sudo]

[sudo] needs root: Docker reports only the active store, so `store` measures both with du.

  A leftover store is invisible to docker: its images and containers reappear only after
  switching back. To reclaim it, switch to it (features.containerd-snapshotter true or false
  in /etc/docker/daemon.json, then restart docker), run `dsys prune`, and switch back.

Examples:
  dsys df                               Disk usage summary per type
  dsys df -v                            Per image, container, volume and cache entry
  dsys info --format '{{.ServerVersion}}'
  dsys events --since 10m               Events from the last 10 minutes, then keep streaming
  dsys events --since 1h --until 0s     Last hour only, then exit
  dsys prune                            Prune everything unused, named volumes included
  dsys store                            Which image store is active, and what the other still holds
EOF
}

function dsys() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _dsys_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    events)  _dsys_events "$@" ;;
    prune)   _dsys_prune "$@" ;;
    store)   _dsys_store "$@" ;;
    df|info) docker system "$CMD" "$@" ;;
    *)       echo "Unknown command: $CMD" >&2; echo "" >&2; _dsys_help >&2; return 1 ;;
  esac
}
