# LXD container management shortcut

# Every command selects containers by matching this table, so a pattern picks what `lx ls` shows.
_lx_table() {
  {
    printf 'NAME\tSTATE\tIPV4\tIPV6\tTYPE\tSNAPSHOTS\n'
    lxc list -c ns46tS --format csv | _shorti_csv_to_tsv
  } | column -t -s $'\t'
}

_lx_names() { _shorti_keys 1 "$(_lx_table)" containers "$@"; }
_lx_one()   { _shorti_key 1 "$(_lx_table)" containers "$@"; }

# Green running, red stopped, yellow in between (frozen, error). Header stays plain.
# Skipped when piped so grep sees plain text.
_lx_color_rows() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} $2 == "RUNNING" {print "\033[32m" $0 "\033[0m"; next} $2 == "STOPPED" {print "\033[31m" $0 "\033[0m"; next} {print "\033[33m" $0 "\033[0m"}'
}

_lx_ls() { _shorti_print_matches "$(_lx_table)" containers _lx_color_rows "$@"; }

_lx_bash() { _lx_exec bash "$@"; }
_lx_sh()   { _lx_exec sh "$@"; }

# A user gets a login shell through su, so their own environment and PATH apply.
_lx_exec() {
  local shell="$1" pattern="$2" user="$3" name
  if [ -z "$pattern" ]; then
    echo "Usage: lx $shell <container> [user]" >&2
    return 1
  fi
  name=$(_lx_one "$pattern") || return 1
  echo "Executing $shell on container: $name"
  if [ -z "$user" ]; then
    lxc exec "$name" -- "$shell"
  else
    lxc exec "$name" -- su - "$user" -c "$shell"
  fi
}

_lx_cp_help() {
  cat <<'EOF'
Usage: lx cp <to|from> <container> <src> <dest>
  to   <container> <src> <dest>   Copy a file or directory from host to the one matching container
  from <container> <src> <dest>   Copy a file or directory from the one matching container to host

A directory lands inside <dest>: 'lx cp to web ./conf /etc' creates /etc/conf.

Examples:
  lx cp to web ./app.conf /etc/app.conf
  lx cp to web ./conf /etc
  lx cp from web /var/log/app ./logs
EOF
}

# -r only for directories: with it lxc nests the source under <dest> by name,
# which would turn a file copy to /tmp/x into /tmp/x/<file>.
_lx_push() {
  local recursive=()
  [ -d "$2" ] && recursive=(-r)
  lxc file push "${recursive[@]}" "$2" "$1/$3"
}

# A stopped container cannot run `test`, so it falls back to a plain file pull.
_lx_pull() {
  local recursive=()
  lxc exec "$1" -- test -d "$2" 2>/dev/null && recursive=(-r)
  lxc file pull "${recursive[@]}" "$1/$2" "$3"
}

# <container> is a pattern that must match exactly one container.
_lx_cp() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lx_cp_help; return; fi
  if [ "$1" != "to" ] && [ "$1" != "from" ]; then
    echo "Unknown cp option: $1. Use 'lx cp help' for usage." >&2
    return 1
  fi
  if [ -z "$2" ] || [ -z "$3" ] || [ -z "$4" ]; then
    echo "Usage: lx cp $1 <container> <src> <dest>" >&2
    return 1
  fi
  local name
  name=$(_lx_one "$2") || return 1
  if [ "$1" == "to" ]; then _lx_push "$name" "$3" "$4"; else _lx_pull "$name" "$3" "$4"; fi
}

# Plain `lxc delete`, like `d rm`: a running container is refused and reported.
_lx_rm() {
  local table rows
  table=$(_lx_table)
  rows=$(_shorti_rows "$table" containers "$@") || return 1
  _shorti_confirm_rm "$table" containers "$rows" _lx_color_rows || return 0
  awk '{print $1}' <<< "$rows" | _shorti_remove containers lxc delete
}

_lx_start_stop() {
  local cmd="$1" names
  shift
  names=$(_lx_names "$@") || return 1
  echo "Executing [$cmd] command on $(_shorti_count "$names") containers..."
  xargs -r lxc "$cmd" <<< "$names"
}

_lx_snap_help() {
  cat <<'EOF'
Usage: lx snap <command> [args ...]
Commands:
  new     <container> [name]        Create a snapshot (auto-named without a name)
  ls      [pattern ...]             List snapshots of all or matching containers
  restore <container> <snapshot>    Restore a container to a snapshot
  rm      <container> <snapshot>    Delete a snapshot

<container> is a pattern that must match exactly one container.

Examples:
  lx snap new web before-upgrade
  lx snap ls web
  lx snap restore web before-upgrade
  lx snap rm web before-upgrade
EOF
}

_lx_snap_new() {
  if [ -z "$1" ]; then
    echo "Usage: lx snap new <container> [name]" >&2
    return 1
  fi
  local name
  name=$(_lx_one "$1") || return 1
  lxc snapshot "$name" "${@:2}"
}

_lx_snap_ls() {
  local names c
  names=$(_lx_names "$@") || return 1
  while IFS= read -r c; do
    _shorti_print "**** Snapshots of $c"
    lxc info "$c" | sed -n '/Snapshots:/,$p'
  done <<< "$names"
}

# restore and rm: the one matching container, plus the snapshot name.
_lx_snap_target() {
  local sub="$1"
  if [ -z "$2" ] || [ -z "$3" ]; then
    echo "Usage: lx snap $sub <container> <snapshot>" >&2
    return 1
  fi
  _lx_one "$2"
}

_lx_snap() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lx_snap_help; return; fi
  local sub="$1" name
  shift
  case "$sub" in
    new)     _lx_snap_new "$@" ;;
    ls)      _lx_snap_ls "$@" ;;
    restore) name=$(_lx_snap_target restore "$@") || return 1; lxc restore "$name" "$2" ;;
    rm)      name=$(_lx_snap_target rm "$@") || return 1; lxc delete "$name/$2" ;;
    *)       echo "Unknown snap command: $sub" >&2; echo "" >&2; _lx_snap_help >&2; return 1 ;;
  esac
}

_lx_help() {
  cat <<'EOF'
Usage: lx <command> [args ...]
Commands:
  ls    [pattern ...]              List all or matching containers
  bash  <container> [user]         Open bash in the one matching container (optionally as user)
  sh    <container> [user]         Open sh in the one matching container (optionally as user)
  cp    <to|from> ...              Copy a file or directory between host and container ('lx cp help')
  rm    [pattern ...]              Remove all or matching containers (with confirmation)
  start [pattern ...]              Start all or matching containers
  stop  [pattern ...]              Stop all or matching containers
  snap  <new|ls|restore|rm> ...    Manage container snapshots ('lx snap help')

Examples:
  lx ls
  lx ls web db
  lx bash web
  lx bash web root
  lx cp to web ./app.conf /etc/app.conf
  lx cp from web /var/log/app ./logs
  lx rm old-test
  lx start web db
  lx stop web db
  lx snap new web before-upgrade
EOF
}

function lx() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lx_help; return; fi
  _shorti_require lxc || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)    _lx_ls "$@" ;;
    bash)  _lx_bash "$@" ;;
    sh)    _lx_sh "$@" ;;
    cp)    _lx_cp "$@" ;;
    rm)    _lx_rm "$@" ;;
    start) _lx_start_stop start "$@" ;;
    stop)  _lx_start_stop stop "$@" ;;
    snap)  _lx_snap "$@" ;;
    *)     echo "Unknown command: $CMD" >&2; echo "" >&2; _lx_help >&2; return 1 ;;
  esac
}
