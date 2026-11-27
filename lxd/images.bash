# LXD image management shortcut

# Every command selects images by matching this table, so a pattern picks what `lxi ls` shows.
# Fingerprint first: it is the key every other command acts on.
_lxi_table() {
  {
    printf 'FINGERPRINT\tALIAS\tDESCRIPTION\tARCH\tTYPE\tSIZE\tUPLOADED\n'
    lxc image list -c fldatsu --format csv | _shorti_csv_to_tsv
  } | column -t -s $'\t'
}

_lxi_ids() { _shorti_keys 1 "$(_lxi_table)" images "$@"; }

_lxi_ls() { _shorti_print_matches "$(_lxi_table)" images cat "$@"; }

_lxi_info() {
  if [ -z "$1" ]; then
    echo "Which image to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local images img
  images=$(_lxi_ids "$@") || return 1
  while IFS= read -r img; do
    echo "===== Inspecting image: $img ====="
    lxc image info "$img"
  done <<< "$images"
}

_lxi_rm() {
  local table rows
  table=$(_lxi_table)
  rows=$(_shorti_rows "$table" images "$@") || return 1
  _shorti_confirm_rm "$table" images "$rows" || return 0
  awk '{print $1}' <<< "$rows" | _shorti_remove images lxc image delete
}

_lxi_pull() {
  if [ -z "$1" ]; then
    echo "Usage: lxi pull <image> [remote]" >&2
    return 1
  fi
  local image="$1" remote="${2:-images}"
  echo "Copying ${remote}:${image} into the local image store..."
  lxc image copy "${remote}:${image}" local:
}

_lxi_help() {
  cat <<'EOF'
Usage: lxi <command> [args ...]
Commands:
  ls   [pattern ...]      List all or matching images
  info <pattern ...>      Show details of matching images
  rm   [pattern ...]      Delete all or matching images (with confirmation)
  pull <image> [remote]   Copy an image from a remote into the local store (default remote 'images')

Examples:
  lxi ls
  lxi ls ubuntu alpine
  lxi info ubuntu
  lxi rm alpine
  lxi pull ubuntu/24.04
  lxi pull alpine/edge images
EOF
}

function lxi() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _lxi_help; return; fi
  _shorti_require lxc || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)   _lxi_ls "$@" ;;
    info) _lxi_info "$@" ;;
    rm)   _lxi_rm "$@" ;;
    pull) _lxi_pull "$@" ;;
    *)    echo "Unknown command: $CMD" >&2; echo "" >&2; _lxi_help >&2; return 1 ;;
  esac
}
