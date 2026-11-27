# Docker container management function

# Every command selects containers by matching this table, so a pattern picks what `d ls` shows.
_d_table() {
  docker container ls -a --format "table {{.ID}}\t{{.Names}}\t{{.Image}}\t{{.CreatedAt}}\t{{.State}}\t{{.Status}}\t{{.Networks}}"
}

_d_rows() { _shorti_rows "$(_d_table)" containers "$@"; }
_d_ids()  { _shorti_keys 1 "$(_d_table)" containers "$@"; }
_d_running() { _shorti_match "$(_d_table)" "$@" | grep -wFf <(docker container ls -q); }

_d_one()  { _shorti_one "$(_d_table)" containers "$@"; }

# ANSI color for a container: green running, red exited or dead, yellow in between
# (created, restarting, paused, removing, or running with its health check still starting).
_d_state_color() {
  case "$1" in
    running)
      if [[ $2 == *"health: starting"* ]]; then echo 33; else echo 32; fi ;;
    exited|dead) echo 31 ;;
    *) echo 33 ;;
  esac
}

# Paint rows by the state of the container whose ID starts the row.
# Skipped when piped so grep sees plain text.
_d_color_rows() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  local -A color=()
  local id state status line
  while read -r id state status; do
    color[$id]=$(_d_state_color "$state" "$status")
  done < <(docker container ls -a --format '{{.ID}} {{.State}} {{.Status}}')
  while IFS= read -r line; do
    id=${line%% *}
    if [[ -v color[$id] ]]; then printf '\033[%sm%s\033[0m\n' "${color[$id]}" "$line"; else echo "$line"; fi
  done
}

_d_ls() { _shorti_print_matches "$(_d_table)" containers _d_color_rows "$@"; }

# Matches its own row, so ports are searchable.
_d_lsp() {
  _shorti_print_matches "$(docker container ls -a --format "table {{.ID}}\t{{.Names}}\t{{.Ports}}")" containers _d_color_rows "$@"
}

_d_mnt() {
  local CONTAINERS c
  CONTAINERS=$(_d_ids "$@") || return 1
  while IFS= read -r c; do
    # Bind mounts have no name, only a host path.
    docker inspect "$c" --format '{{.Name}}:{{range .Mounts}}
  - {{if .Name}}{{.Name}}{{else}}{{.Source}}{{end}} → {{.Destination}}{{end}}'
  done <<< "$CONTAINERS"
}

_d_bash() { _d_exec bash "$@"; }
_d_sh()   { _d_exec sh "$@"; }

# No path on the shell: `docker exec` finds it on the container's PATH (/bin or /usr/bin).
_d_exec() {
  local shell="$1" pattern="$2" user="$3"
  if [ -z "$pattern" ]; then
    echo "Usage: d $shell <container> [user]" >&2
    return 1
  fi
  local row id as_user=()
  row=$(_d_one "$pattern") || return 1
  id=$(awk '{print $1}' <<< "$row")
  [ -n "$user" ] && as_user=(-u "$user")
  echo "Executing $shell on container: $(awk '{print $2}' <<< "$row") ($id)"
  docker exec "${as_user[@]}" -it "$id" "$shell"
}

_d_cp_help() {
  cat <<'EOF'
Usage: d cp <to|from> <container> <src> <dest>
  to   <container> <src> <dest>   Copy a file or directory from host to the one matching container
  from <container> <src> <dest>   Copy a file or directory from the one matching container to host

A directory goes inside <dest> when <dest> exists, else it becomes <dest>.

Examples:
  d cp to myapp ./file.txt /tmp/file.txt
  d cp to myapp ./conf /etc/app
  d cp from myapp /var/log/app ./logs
EOF
}

_d_push() { docker cp "$2" "$1:$3"; }
_d_pull() { docker cp "$1:$2" "$3"; }

_d_cp() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _d_cp_help; return; fi
  if [ "$1" != "to" ] && [ "$1" != "from" ]; then
    echo "Unknown cp option: $1. Use 'd cp help' for usage." >&2
    return 1
  fi
  if [ -z "$2" ] || [ -z "$3" ] || [ -z "$4" ]; then
    echo "Usage: d cp $1 <container> <src> <dest>" >&2
    return 1
  fi
  local id
  id=$(_shorti_key 1 "$(_d_table)" containers "$2") || return 1
  if [ "$1" == "to" ]; then _d_push "$id" "$3" "$4"; else _d_pull "$id" "$3" "$4"; fi
}

# `docker logs -f` follows a single container, hence _d_one.
_d_tail() {
  if [ -z "$1" ]; then
    echo "Usage: d tail <pattern ...>" >&2
    return 1
  fi
  local row
  row=$(_d_one "$@") || return 1
  echo "Tailing logs for container: $(awk '{print $2}' <<< "$row")"
  docker logs -f "$(awk '{print $1}' <<< "$row")"
}

_d_logs() {
  local CONTAINERS c
  CONTAINERS=$(_d_ids "$@") || return 1
  while IFS= read -r c; do
    echo "===== Logs for container: $c ====="
    docker logs "$c"
  done <<< "$CONTAINERS"
}

_d_rm() {
  local TABLE ROWS
  TABLE=$(_d_table)
  ROWS=$(_shorti_rows "$TABLE" containers "$@") || return 1
  _shorti_confirm_rm "$TABLE" containers "$ROWS" _d_color_rows || return 0
  awk '{print $1}' <<< "$ROWS" | _shorti_remove containers docker container rm
}

_d_start_stop() {
  local CMD="$1"
  shift
  local IDS
  IDS=$(_d_ids "$@") || return 1
  echo "Executing [$CMD] command on $(_shorti_count "$IDS") containers..."
  xargs -r docker container "$CMD" <<< "$IDS"
}

_d_info() {
  if [ -z "$1" ]; then
    echo "Which container to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local CONTAINERS c
  CONTAINERS=$(_d_ids "$@") || return 1
  while IFS= read -r c; do
    echo "===== Inspecting container: $c ====="
    docker container inspect "$c"
  done <<< "$CONTAINERS"
}

_d_stats() {
  local FMT='{{.ID}}\t{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.PIDs}}'
  local IDS body
  IDS=$(_d_running "$@" | awk '{print $1}')
  if [ -z "$IDS" ]; then
    echo "No running containers match the pattern." >&2
    return 1
  fi
  body=$(xargs docker stats --no-stream --format "$FMT" <<< "$IDS" | sort -t$'\t' -k5 -nr)
  { printf 'ID\tNAME\tCPU %%\tMEM USAGE / LIMIT\tMEM %%\tPIDS\n'; echo "$body"; } | column -t -s $'\t'
}

_d_top() {
  if [ -z "$1" ]; then
    echo "Which container? Specify one or more patterns." >&2
    return 1
  fi
  local MATCHES row
  MATCHES=$(_d_running "$@")
  if [ -z "$MATCHES" ]; then
    echo "No running containers match the pattern." >&2
    return 1
  fi
  while IFS= read -r row; do
    echo "===== Processes in container: $(awk '{print $2}' <<< "$row") ====="
    docker top "$(awk '{print $1}' <<< "$row")"
    echo ""
  done <<< "$MATCHES"
}

# The container ID in a PID's cgroup path (cgroup v1 /docker/<id>, v2 docker-<id>.scope).
_d_pid_cid() {
  head -n 1 "/proc/$1/cgroup" 2>/dev/null | grep -oE 'docker[-/][0-9a-f]{12,}' | grep -oE '[0-9a-f]{12,}' | head -n 1
}

_d_pid() {
  if [ -z "$1" ]; then
    echo "Usage: d pid <pid>" >&2
    return 1
  fi
  [ -e "/proc/$1" ] || { echo "PID $1 does not exist" >&2; return 1; }
  local cid name
  cid=$(_d_pid_cid "$1")
  [ -n "$cid" ] || { echo "PID $1 is not in any docker container" >&2; return 1; }
  name=$(docker inspect --format '{{.Name}}' "$cid" 2>/dev/null | sed 's|^/||')
  echo "PID $1 → ${name:-unknown container} (${cid:0:12})"
}

# Same set as `docker container prune`, but listed first and asked once.
_d_prune() {
  local TABLE ROWS
  TABLE=$(_d_table)
  ROWS=$(_shorti_match "$TABLE" | _shorti_keep_keys 1 "$(docker container ls -aq -f status=exited -f status=created -f status=dead)")
  if [ -z "$ROWS" ]; then
    echo "No stopped containers."
    return 0
  fi
  _shorti_confirm_rm "$TABLE" containers "$ROWS" _d_color_rows || return 0
  awk '{print $1}' <<< "$ROWS" | _shorti_remove containers docker container rm
}

_d_help() {
  cat <<'EOF'
Usage: d <command> [args ...]
Commands:
  ls      [pattern ...]               List all or matching containers
  lsp     [pattern ...]               List containers with their ports
  mnt     [pattern ...]               Show the mounts of all or matching containers
  bash    <container> [user]          Open bash in the one matching container, optionally as user
  sh      <container> [user]          Open sh in the one matching container, optionally as user
  cp      <to|from> <container> ...   Copy a file or directory to or from a container ('d cp help')
  tail    <pattern ...>               Follow the logs of the one matching container
  logs    [pattern ...]               Print the logs of all or matching containers
  rm      [pattern ...]               Remove all or matching containers (with confirmation)
  start   [pattern ...]               Start all or matching containers
  stop    [pattern ...]               Stop all or matching containers
  restart [pattern ...]               Restart all or matching containers
  info    <pattern ...>               Inspect matching containers (docker inspect)
  stats   [pattern ...]               Show a CPU/MEM/PIDs snapshot, sorted by MEM% desc
  top     <pattern ...>               List processes inside matching running containers
  pid     <pid>                       Find which container owns a host PID
  prune                               Remove all stopped containers (with confirmation)

Examples:
  d ls
  d ls myapp web
  d mnt myapp
  d bash myapp
  d bash myapp root
  d cp to myapp ./file.txt /tmp/file.txt
  d tail web
  d logs myapp
  d rm oldapp tempapp
  d stop myapp web
  d restart myapp
  d info myapp
  d stats
  d top web
  d pid 35896
  d prune
EOF
}

function d() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _d_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)      _d_ls "$@" ;;
    lsp)     _d_lsp "$@" ;;
    mnt)     _d_mnt "$@" ;;
    bash)    _d_bash "$@" ;;
    sh)      _d_sh "$@" ;;
    cp)      _d_cp "$@" ;;
    tail)    _d_tail "$@" ;;
    logs)    _d_logs "$@" ;;
    rm)      _d_rm "$@" ;;
    start)   _d_start_stop start "$@" ;;
    stop)    _d_start_stop stop "$@" ;;
    restart) _d_start_stop restart "$@" ;;
    info)    _d_info "$@" ;;
    stats)   _d_stats "$@" ;;
    top)     _d_top "$@" ;;
    pid)     _d_pid "$@" ;;
    prune)   _d_prune ;;
    *)       echo "Unknown command: $CMD" >&2; echo "" >&2; _d_help >&2; return 1 ;;
  esac
}
