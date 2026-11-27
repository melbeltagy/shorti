# LXD storage pool management shortcut

# Every command selects pools by matching this table, so a pattern picks what `lxp ls` shows.
# USED BY comes last so rows color by it, like `dn ls`.
_lxp_table() {
  {
    printf 'NAME\tDRIVER\tSOURCE\tDESCRIPTION\tSTATE\tUSED BY\n'
    lxc storage list -c nDsdSu --format csv | _shorti_csv_to_tsv
  } | column -t -s $'\t'
}

_lxp_names() { _shorti_keys 1 "$(_lxp_table)" pools "$@"; }

_lxp_ls() { _shorti_print_matches "$(_lxp_table)" pools _shorti_color_count "$@"; }

_lxp_info() {
  if [ -z "$1" ]; then
    echo "Which pool to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local pools pool
  pools=$(_lxp_names "$@") || return 1
  while IFS= read -r pool; do
    echo "===== Inspecting pool: $pool ====="
    lxc storage info "$pool"
    lxc storage show "$pool"
  done <<< "$pools"
}

_lxp_mk() {
  if [ -z "$1" ] || [ -z "$2" ]; then
    echo "Usage: lxp mk <pool> <driver> [key=value ...]" >&2
    return 1
  fi
  lxc storage create "$@"
}

# `lxc storage delete` takes one pool, hence -n1. A pool still holding volumes is refused.
_lxp_rm() {
  local table rows
  table=$(_lxp_table)
  rows=$(_shorti_rows "$table" pools "$@") || return 1
  _shorti_confirm_rm "$table" pools "$rows" _shorti_color_count || return 0
  awk '{print $1}' <<< "$rows" | _shorti_remove pools -n1 lxc storage delete
}

_lxp_help() {
  cat <<'EOF'
Usage: lxp <command> [args ...]
Commands:
  ls   [pattern ...]                    List all or matching storage pools
  info <pattern ...>                    Show usage and config of matching pools
  mk   <pool> <driver> [key=value ...]  Create a storage pool
  rm   [pattern ...]                    Delete all or matching pools (with confirmation)

Volumes live under 'lxv'. A pool that still holds volumes cannot be deleted:
remove its volumes first ('lxv rm').

Examples:
  lxp ls
  lxp info default
  lxp mk fast dir
  lxp mk pool1 zfs size=20GB
  lxp rm old-pool
EOF
}

function lxp() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lxp_help; return; fi
  _shorti_require lxc || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)   _lxp_ls "$@" ;;
    info) _lxp_info "$@" ;;
    mk)   _lxp_mk "$@" ;;
    rm)   _lxp_rm "$@" ;;
    *)    echo "Unknown command: $CMD" >&2; echo "" >&2; _lxp_help >&2; return 1 ;;
  esac
}
