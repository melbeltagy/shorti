# Docker volumes management function

# Every command selects volumes by matching this table, so a pattern picks what `dv ls` shows.
# Built from `docker system df -v`: `docker volume ls` has no size or link count.
# CONTAINERS counts running and stopped ones, like `di ls` and `dn ls`.
_dv_table() {
  {
    printf 'DRIVER\tVOLUME NAME\tSIZE\tCONTAINERS\n'
    docker system df -v --format '{{range .Volumes}}{{.Driver}}{{"\t"}}{{.Name}}{{"\t"}}{{.Size}}{{"\t"}}{{.Links}}
{{end}}' | sort -t$'\t' -k2,2
  } | column -t -s $'\t'
}

_dv_names() { _shorti_keys 2 "$(_dv_table)" volumes "$@"; }

_dv_ls() { _shorti_print_matches "$(_dv_table)" volumes _shorti_color_count "$@"; }

_dv_rm() {
  local TABLE ROWS
  TABLE=$(_dv_table)
  ROWS=$(_shorti_rows "$TABLE" volumes "$@") || return 1
  _shorti_confirm_rm "$TABLE" volumes "$ROWS" _shorti_color_count || return 0
  awk '{print $2}' <<< "$ROWS" | _shorti_remove volumes docker volume rm
}

_dv_info() {
  if [ -z "$1" ]; then
    echo "Which volume to inspect? Specify one or more patterns." >&2
    return 1
  fi
  local VOLUMES
  VOLUMES=$(_dv_names "$@") || return 1
  while IFS= read -r v; do
    echo "===== Inspecting volume: $v ====="
    docker volume inspect "$v"
  done <<< "$VOLUMES"
}

_dv_who() {
  local VOLUMES
  VOLUMES=$(_dv_names "$@") || return 1
  {
    printf 'VOLUME\tCONTAINER\tIMAGE\tSTATUS\n'
    while IFS= read -r v; do
      local rows
      rows=$(docker ps -a --filter volume="$v" --format '{{.Names}}	{{.Image}}	{{.Status}}')
      if [ -z "$rows" ]; then
        printf '%s\t(unused)\t\t\n' "$v"
      else
        while IFS= read -r row; do
          printf '%s\t%s\n' "$v" "$row"
        done <<< "$rows"
      fi
    done <<< "$VOLUMES"
  } | column -t -s $'\t' | _shorti_color_who
}

# Not `docker volume prune`: since Docker 23 it keeps named volumes unless given --all.
# Removing the listed names also guarantees only what was confirmed goes.
_dv_prune() {
  local TABLE ROWS
  TABLE=$(_dv_table)
  ROWS=$(_shorti_match "$TABLE" | awk '$NF == 0')
  if [ -z "$ROWS" ]; then
    echo "No unused volumes."
    return 0
  fi
  _shorti_confirm_rm "$TABLE" volumes "$ROWS" _shorti_color_count || return 0
  awk '{print $2}' <<< "$ROWS" | _shorti_remove volumes docker volume rm
}

_dv_help() {
  cat <<'EOF'
Usage: dv <command> [args ...]
Commands:
  ls    [pattern ...]   List all or matching volumes with size and container count
  rm    [pattern ...]   Remove all or matching volumes (with confirmation)
  info  <pattern ...>   Inspect matching volumes
  who   [pattern ...]   List the containers using each volume
  prune                 Remove all unused volumes (with confirmation)

Examples:
  dv ls
  dv ls data backup
  dv rm oldvolume tempvolume
  dv info myvolume cache
  dv who data
  dv prune
EOF
}

function dv() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _dv_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)    _dv_ls "$@" ;;
    rm)    _dv_rm "$@" ;;
    info)  _dv_info "$@" ;;
    who)   _dv_who "$@" ;;
    prune) _dv_prune ;;
    *)     echo "Unknown command: $CMD" >&2; echo "" >&2; _dv_help >&2; return 1 ;;
  esac
}
