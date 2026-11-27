# LXD network management shortcut

# Every command selects networks by matching this table, so a pattern picks what `lxn ls` shows.
# USED BY comes last so rows color by it, like `dn ls`.
_lxn_table() {
  {
    printf 'NAME\tTYPE\tMANAGED\tIPV4\tIPV6\tDESCRIPTION\tSTATE\tUSED BY\n'
    lxc network list -c ntm46dsu --format csv | _shorti_csv_to_tsv
  } | column -t -s $'\t'
}

_lxn_names() { _shorti_keys 1 "$(_lxn_table)" networks "$@"; }

# The network for conn, disc and leases: the pattern must match exactly one.
_lxn_one() { _shorti_key 1 "$(_lxn_table)" networks "$@"; }

_lxn_ls() { _shorti_print_matches "$(_lxn_table)" networks _shorti_color_count "$@"; }

_lxn_info() {
  if [ -z "$1" ]; then
    echo "Which network to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local networks net
  networks=$(_lxn_names "$@") || return 1
  while IFS= read -r net; do
    echo "===== Inspecting network: $net ====="
    lxc network show "$net"
  done <<< "$networks"
}

# `lxc network delete` takes one network, hence -n1.
_lxn_rm() {
  local table rows
  table=$(_lxn_table)
  rows=$(_shorti_rows "$table" networks "$@") || return 1
  _shorti_confirm_rm "$table" networks "$rows" _shorti_color_count || return 0
  awk '{print $1}' <<< "$rows" | _shorti_remove networks -n1 lxc network delete
}

_lxn_mk() {
  if [ -z "$1" ]; then
    echo "Usage: lxn mk <name> [key=value ...]" >&2
    return 1
  fi
  lxc network create "$@"
}

_lxn_leases() {
  if [ -z "$1" ]; then
    echo "Usage: lxn leases <network>" >&2
    return 1
  fi
  local net
  net=$(_lxn_one "$@") || return 1
  lxc network list-leases "$net"
}

# conn and disc: the one matching network, then every matching container.
_lxn_attach() {
  local sub="$1" action="$2" net names c
  if [ -z "$3" ] || [ -z "$4" ]; then
    echo "Usage: lxn $sub <network> <container ...>" >&2
    return 1
  fi
  net=$(_lxn_one "$3") || return 1
  names=$(_lx_names "${@:4}") || return 1
  echo "Running [$action] for $(_shorti_count "$names") containers on $net..."
  while IFS= read -r c; do lxc network "$action" "$net" "$c"; done <<< "$names"
}

_lxn_help() {
  cat <<'EOF'
Usage: lxn <command> [args ...]
Commands:
  ls     [pattern ...]              List all or matching networks
  info   <pattern ...>              Show config of matching networks
  rm     [pattern ...]              Delete all or matching networks (with confirmation)
  mk     <name> [key=value ...]     Create a network
  leases <network>                  List DHCP leases of the one matching network
  conn   <network> <container ...>  Attach matching containers to the one matching network
  disc   <network> <container ...>  Detach matching containers from the one matching network

Examples:
  lxn ls
  lxn ls lxdbr
  lxn info lxdbr0
  lxn rm old-net
  lxn mk devnet ipv6.address=none
  lxn leases lxdbr0
  lxn conn devnet web db
  lxn disc devnet web db
EOF
}

function lxn() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lxn_help; return; fi
  _shorti_require lxc || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)     _lxn_ls "$@" ;;
    info)   _lxn_info "$@" ;;
    rm)     _lxn_rm "$@" ;;
    mk)     _lxn_mk "$@" ;;
    leases) _lxn_leases "$@" ;;
    conn)   _lxn_attach conn attach "$@" ;;
    disc)   _lxn_attach disc detach "$@" ;;
    *)      echo "Unknown command: $CMD" >&2; echo "" >&2; _lxn_help >&2; return 1 ;;
  esac
}
