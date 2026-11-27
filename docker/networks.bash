# Docker network management shortcut

# Every command selects networks by matching this table, so a pattern picks what `dn ls` shows.
# CONTAINERS counts running and stopped ones; `docker network ls` has no such field.
_dn_table() {
  local -A count=()
  local net id name driver scope
  while IFS= read -r net; do [ -n "$net" ] && count[$net]=$(( ${count[$net]:-0} + 1 )); done < <(_dn_used)
  {
    printf 'NETWORK ID\tNAME\tDRIVER\tSCOPE\tCONTAINERS\n'
    while IFS=$'\t' read -r id name driver scope; do
      printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$name" "$driver" "$scope" "${count[$name]:-0}"
    done < <(docker network ls --format '{{.ID}}{{"\t"}}{{.Name}}{{"\t"}}{{.Driver}}{{"\t"}}{{.Scope}}')
  } | column -t -s $'\t'
}

_dn_names() { _shorti_keys 2 "$(_dn_table)" networks "$@"; }

# Networks attached to any container, running or stopped.
_dn_used() { docker ps -a --format '{{.Networks}}' | tr ',' '\n'; }

_dn_ls() { _shorti_print_matches "$(_dn_table)" networks _shorti_color_count "$@"; }

_dn_info() {
  if [ -z "$1" ]; then
    echo "Which network to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local NETWORKS
  NETWORKS=$(_dn_names "$@") || return 1
  while IFS= read -r net; do
    echo "===== Inspecting network: $net ====="
    docker network inspect "$net"
  done <<< "$NETWORKS"
}

_dn_rm() {
  local TABLE ROWS
  TABLE=$(_dn_table)
  ROWS=$(_shorti_rows "$TABLE" networks "$@") || return 1
  _shorti_confirm_rm "$TABLE" networks "$ROWS" _shorti_color_count || return 0
  awk '{print $2}' <<< "$ROWS" | _shorti_remove networks docker network rm
}

_dn_mk() {
  if [ -z "$1" ]; then
    echo "Usage: dn mk <name>" >&2
    return 1
  fi
  docker network create "$1"
}

# Connect or disconnect ($1) the containers matching the patterns to the one matching network.
_dn_attach() {
  local ACTION="$1"
  if [ -z "$2" ] || [ -z "$3" ]; then
    echo "Usage: dn ${ACTION:0:4} <network> <container ...>" >&2
    return 1
  fi
  local NET IDS
  NET=$(_shorti_key 2 "$(_dn_table)" networks "$2") || return 1
  shift 2
  IDS=$(_d_ids "$@") || return 1
  echo "Running $ACTION for $(_shorti_count "$IDS") containers on $NET..."
  while IFS= read -r c; do docker network "$ACTION" "$NET" "$c"; done <<< "$IDS"
}

# Networks no container references. Docker's predefined ones can't be removed.
_dn_unused() {
  docker network ls --format '{{.Name}}' | grep -vxFf <(_dn_used; printf '%s\n' bridge host none)
}

# Same set as `docker network prune`, but listed first and asked once.
_dn_prune() {
  local TABLE ROWS
  TABLE=$(_dn_table)
  ROWS=$(_shorti_match "$TABLE" | _shorti_keep_keys 2 "$(_dn_unused)")
  if [ -z "$ROWS" ]; then
    echo "No unused networks."
    return 0
  fi
  _shorti_confirm_rm "$TABLE" networks "$ROWS" _shorti_color_count || return 0
  awk '{print $2}' <<< "$ROWS" | _shorti_remove networks docker network rm
}

_dn_help() {
  cat <<'EOF'
Usage: dn <command> [args ...]
Commands:
  ls    [pattern ...]              List all or matching networks with their container count
  info  <pattern ...>              Inspect matching networks
  rm    [pattern ...]              Remove all or matching networks (with confirmation)
  mk    <name>                     Create a network
  conn  <network> <container ...>  Connect matching containers to the one matching network
  disc  <network> <container ...>  Disconnect matching containers from the one matching network
  prune                            Remove all unused networks (with confirmation)

Examples:
  dn ls
  dn ls mynet bridge
  dn info mynet
  dn rm oldnet tempnet
  dn mk devnet
  dn conn devnet myapp web
  dn disc devnet myapp web
  dn prune
EOF
}

function dn() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _dn_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)    _dn_ls "$@" ;;
    info)  _dn_info "$@" ;;
    rm)    _dn_rm "$@" ;;
    mk)    _dn_mk "$@" ;;
    conn)  _dn_attach connect "$@" ;;
    disc)  _dn_attach disconnect "$@" ;;
    prune) _dn_prune ;;
    *)     echo "Unknown command: $CMD" >&2; echo "" >&2; _dn_help >&2; return 1 ;;
  esac
}
