# LXD storage volume management shortcut
#
# Volumes are scoped to a pool, so these take pool and volume names rather than
# patterns. Pool operations (create, delete) live in 'lxp'.

_lxv_pools() {
  lxc storage list -c n --format csv
}

_lxv_table() {
  {
    printf 'TYPE\tNAME\tDESCRIPTION\tCONTENT\tUSED BY\tUSAGE\n'
    lxc storage volume list "$1" -c tndcuU --format csv | _shorti_csv_to_tsv
  } | column -t -s $'\t'
}

# Every pool, or the one given. The count goes to stderr so pipes get data only.
_lxv_ls() {
  local pools pool table total=0
  pools=${1:-$(_lxv_pools)}
  while IFS= read -r pool; do
    [ -z "$pool" ] && continue
    _shorti_print "**** Volumes in pool: $pool"
    table=$(_lxv_table "$pool")
    echo "$table"
    total=$((total + $(tail -n +2 <<< "$table" | grep -c .)))
  done <<< "$pools"
  echo "============================================" >&2
  echo "Found $total volumes." >&2
}

_lxv_info() {
  if [ -z "$1" ] || [ -z "$2" ]; then
    echo "Usage: lxv info <pool> <volume>" >&2
    return 1
  fi
  echo "===== Inspecting volume: $1/$2 ====="
  lxc storage volume info "$1" "$2"
  lxc storage volume show "$1" "$2"
}

_lxv_rm() {
  if [ -z "$1" ] || [ -z "$2" ]; then
    echo "Usage: lxv rm <pool> <volume ...>" >&2
    return 1
  fi
  local pool="$1"
  shift
  echo "Removing the following $# volumes from pool '$pool':"
  printf '%s\n' "$@"
  _shorti_confirm || return 0
  printf '%s\n' "$@" | _shorti_remove volumes -n1 lxc storage volume delete "$pool"
}

_lxv_help() {
  cat <<'EOF'
Usage: lxv <command> [args ...]
Commands:
  ls   [pool]                List volumes with usage, in every pool or one
  info <pool> <volume>       Show state and config of a volume
  rm   <pool> <volume ...>   Delete volumes from a pool (with confirmation)

Volumes are scoped to a pool, so info and rm take exact pool and volume names.
Pool operations (create, delete) live in 'lxp'.

Examples:
  lxv ls
  lxv ls default
  lxv info default app-data
  lxv rm default old-data scratch
EOF
}

function lxv() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lxv_help; return; fi
  _shorti_require lxc || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)   _lxv_ls "$@" ;;
    info) _lxv_info "$@" ;;
    rm)   _lxv_rm "$@" ;;
    *)    echo "Unknown command: $CMD" >&2; echo "" >&2; _lxv_help >&2; return 1 ;;
  esac
}
