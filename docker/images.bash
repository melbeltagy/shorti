# Docker images management function

# Every command selects images by matching this table, so a pattern picks what `di ls` shows.
_di_table() {
  docker image ls -a --format 'table {{.ID}}\t{{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}\t{{.Containers}}'
}

_di_rows() { _shorti_rows "$(_di_table)" images "$@"; }
# An image with several tags has one row per tag.
_di_ids() {
  local ids
  ids=$(_shorti_keys 1 "$(_di_table)" images "$@") || return 1
  awk '!seen[$0]++' <<< "$ids"
}

_di_ls() { _shorti_print_matches "$(_di_table)" images _shorti_color_count "$@"; }

_di_pull() {
  local IMAGES
  IMAGES=$(_shorti_match "$(_di_table)" "$@" | awk '$2 != "<none>" && $3 != "<none>" {print $2 ":" $3}')
  if [ -z "$IMAGES" ] && [ $# -gt 0 ]; then
    # No local images match. Treat each argument as a concrete image
    # reference and pull it directly from the registry.
    echo "No local images match. Pulling as image reference(s)..."
    IMAGES=$(printf '%s\n' "$@")
  fi
  while IFS= read -r img; do
    [ -z "$img" ] && continue
    echo "Pulling $img ..."
    docker pull "$img"
  done <<< "$IMAGES"
}

_di_rm() {
  local TABLE ROWS
  TABLE=$(_di_table)
  ROWS=$(_shorti_rows "$TABLE" images "$@") || return 1
  _shorti_confirm_rm "$TABLE" images "$ROWS" _shorti_color_count || return 0
  _di_refs <<< "$ROWS" | _shorti_remove images docker image rm
}

# What to pass to `docker image rm` for table rows on stdin.
# repo:tag only untags (the image goes with its last tag); untagged rows have only an ID.
_di_refs() {
  awk '{ref = ($2 == "<none>" || $3 == "<none>") ? $1 : $2 ":" $3} !seen[ref]++ {print ref}'
}

_di_info() {
  if [ -z "$1" ]; then
    echo "Which image to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local IMAGES
  IMAGES=$(_di_ids "$@") || return 1
  while IFS= read -r img; do
    echo "===== Inspecting image: $img ====="
    docker image inspect "$img"
  done <<< "$IMAGES"
}

# "<short image ID> <TAB> container <TAB> state" for every container. Matched by exact
# image ID: `docker ps --filter ancestor=` also counts images built FROM the image.
_di_container_images() {
  docker ps -aq | xargs -r docker inspect --format '{{slice .Image 7 19}}{{"\t"}}{{slice .Name 1}}{{"\t"}}{{.State.Status}}'
}

# One line per table row and container using it, "(unused)" when none does.
# Untagged images are labelled by their ID.
_di_who_rows() {
  local id repo tag label hits hit
  while read -r id repo tag _; do
    label="$repo:$tag"
    [ "$repo" = "<none>" ] && label=$id
    hits=$(awk -F'\t' -v id="$id" '$1 == id {print $2 "\t" $3}' <<< "$2")
    if [ -z "$hits" ]; then printf '%s\t(unused)\n' "$label"; continue; fi
    while IFS= read -r hit; do printf '%s\t%s\n' "$label" "$hit"; done <<< "$hits"
  done <<< "$1"
}

_di_who() {
  local ROWS USED
  ROWS=$(_di_rows "$@") || return 1
  USED=$(_di_container_images)
  { printf 'IMAGE\tCONTAINER\tSTATE\n'; _di_who_rows "$ROWS" "$USED"; } | column -t -s $'\t' | _shorti_color_who
}

_di_hist() {
  if [ -z "$1" ]; then
    echo "Which image? Specify one or more patterns." >&2
    return 1
  fi
  local IMAGES
  IMAGES=$(_di_ids "$@") || return 1
  while IFS= read -r img; do
    echo "===== History for image: $img ====="
    docker history "$img"
  done <<< "$IMAGES"
}

_di_build() {
  if [ -z "$1" ]; then
    echo "Which tag? Usage: di build <tag>" >&2
    return 1
  fi
  docker build -t "$1" .
}

# Not `docker image prune`: by default it removes only dangling (untagged) images.
# This removes every image no container uses, tagged ones included, after listing them.
_di_prune() {
  local TABLE ROWS
  TABLE=$(_di_table)
  ROWS=$(_shorti_match "$TABLE" | awk '$NF == 0')
  if [ -z "$ROWS" ]; then
    echo "No unused images."
    return 0
  fi
  _shorti_confirm_rm "$TABLE" images "$ROWS" _shorti_color_count || return 0
  _di_refs <<< "$ROWS" | _shorti_remove images docker image rm
}

_di_help() {
  cat <<'EOF'
Usage: di <command> [args ...]
Commands:
  ls    [pattern ...]   List all or matching images
  pull  [pattern ...]   Re-pull local images matching pattern (no arg = all);
                        if none match, pull the argument(s) as image refs
  rm    [pattern ...]   Remove all or matching tags, untagged images by ID (with confirmation)
  info  <pattern ...>   Inspect matching images
  who   [pattern ...]   List the containers using each matching image
  hist  <pattern ...>   Show layer history for matching images
  build <tag>           Build ./Dockerfile into an image tagged <tag>
  prune                 Remove every image no container uses, tagged ones too (with confirmation)

Examples:
  di ls
  di ls ubuntu alpine
  di pull ubuntu alpine
  di rm oldimage tempimage
  di info myimage
  di who postgres
  di hist myimage
  di build myapp:dev
  di prune
EOF
}

function di() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _di_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)    _di_ls "$@" ;;
    pull)  _di_pull "$@" ;;
    rm)    _di_rm "$@" ;;
    info)  _di_info "$@" ;;
    who)   _di_who "$@" ;;
    hist)  _di_hist "$@" ;;
    build) _di_build "$@" ;;
    prune) _di_prune ;;
    *)     echo "Unknown command: $CMD" >&2; echo "" >&2; _di_help >&2; return 1 ;;
  esac
}
