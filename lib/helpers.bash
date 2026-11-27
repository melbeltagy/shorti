# Shared helpers for every shorti command. Not a CLI wrapper: nothing here is meant to be typed.

_shorti_print() {
  echo -e "\033[0;32m$1\033[0m"
}

# Returns 127 (POSIX "command not found") with a friendly message if the CLI is missing.
_shorti_require() {
  command -v "$1" >/dev/null 2>&1 && return 0
  echo "shorti: '$1' is not installed or not on PATH." >&2
  return 127
}

# y/N prompt. Succeeds only on yes; says "Skipped." otherwise.
_shorti_confirm() {
  local reply
  read -rp "${1:-Do you want to continue?} (y/N): " reply
  [[ $reply == [yY] || $reply == [yY][eE][sS] ]] && return 0
  echo "Skipped."
  return 1
}

# Print the rows of a table (header skipped) matching any regex pattern, or all rows.
# Commands select through the same table `ls` prints, so a pattern picks the same items everywhere.
_shorti_match() {
  local table="$1"
  shift
  local pattern="."
  [ $# -gt 0 ] && pattern="$(IFS="|"; echo "$*")"
  tail -n +2 <<< "$table" | grep -E "$pattern"
}

_shorti_count() {
  grep -c . <<< "$1"
}

# Header and matching rows through the colorizer, then the count on stderr so pipes get data only.
# The colorizer runs to completion first, which keeps the footer below the table.
_shorti_print_matches() {
  local table="$1" noun="$2" colorize="$3"
  shift 3
  local rows
  rows=$(_shorti_match "$table" "$@")
  { head -n 1 <<< "$table"; [ -n "$rows" ] && echo "$rows"; } | "$colorize"
  echo "============================================" >&2
  echo "Found $(_shorti_count "$rows") $noun." >&2
}

# Like _shorti_match, but report on stderr and fail when nothing matches.
_shorti_rows() {
  local table="$1" noun="$2"
  shift 2
  local rows
  rows=$(_shorti_match "$table" "$@")
  if [ -z "$rows" ]; then
    echo "No $noun match the pattern." >&2
    return 1
  fi
  echo "$rows"
}

# Like _shorti_rows, but for commands that act on exactly one item: fail when several match.
_shorti_one() {
  local rows
  rows=$(_shorti_rows "$@") || return 1
  if [ "$(_shorti_count "$rows")" -gt 1 ]; then
    echo "Multiple $2 match. Be more specific:" >&2
    echo "$rows" >&2
    return 1
  fi
  echo "$rows"
}

# Column $1 of the rows _shorti_rows would print, failing the same way when nothing
# matches. Piping _shorti_rows into awk instead would return awk's status, 0.
_shorti_keys() {
  local field="$1" rows
  shift
  rows=$(_shorti_rows "$@") || return 1
  awk -v f="$field" '{print $f}' <<< "$rows"
}

# Column $1 of the one row _shorti_one accepts.
_shorti_key() {
  local field="$1" row
  shift
  row=$(_shorti_one "$@") || return 1
  awk -v f="$field" '{print $f}' <<< "$row"
}

# Keep the rows of stdin whose Nth column is one of the keys (one per line).
_shorti_keep_keys() {
  local field="$1" keys="$2"
  local -A keep=()
  local k line cols
  while IFS= read -r k; do [ -n "$k" ] && keep[$k]=1; done <<< "$keys"
  while IFS= read -r line; do
    read -ra cols <<< "$line"
    k=${cols[field - 1]:-}
    if [ -n "$k" ] && [[ -v keep[$k] ]]; then echo "$line"; fi
  done
}

# Paint rows by their last column, a usage count: green when used, red when not.
# The header doesn't end in a number. Skipped when piped so grep sees plain text.
_shorti_color_count() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk '$NF ~ /^[1-9][0-9]*$/ {print "\033[32m" $0 "\033[0m"; next} $NF == "0" {print "\033[31m" $0 "\033[0m"; next} 1'
}

# Paint `who` rows: red for "(unused)", green for rows naming a container. Header stays plain.
_shorti_color_who() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} /\(unused\)/ {print "\033[31m" $0 "\033[0m"; next} {print "\033[32m" $0 "\033[0m"}'
}

# Show the rows about to be removed under their header and ask. Succeeds only on yes.
# An optional colorizer paints them the way `ls` does.
_shorti_confirm_rm() {
  local table="$1" noun="$2" rows="$3" colorize="${4:-cat}"
  echo "Removing the following $(_shorti_count "$rows") $noun:"
  { head -n 1 <<< "$table"; echo "$rows"; } | "$colorize"
  _shorti_confirm
}

# Run the remove command on the refs from stdin. The CLI removes what it can and
# fails on the rest (in use, running, predefined), so success is not assumed.
_shorti_remove() {
  local noun="$1"
  shift
  if xargs -r "$@"; then
    echo "${noun^} removed."
  else
    echo "Some $noun could not be removed, see the errors above." >&2
    return 1
  fi
}

# Empty fields as "-": `column -t` merges empty cells, shifting the columns after them.
_shorti_tsv_dashes() {
  local row=$'\t'$1$'\t'
  row=${row//$'\t\t'/$'\t-\t'}
  row=${row//$'\t\t'/$'\t-\t'}
  row=${row#$'\t'}
  echo "${row%$'\t'}"
}

# csv on stdin to tab-separated rows. lxc quotes values holding commas or newlines
# (an instance with several IPs), so a quoted newline joins the lines with a space.
_shorti_csv_to_tsv() {
  local line row="" quoted=0 i c
  while IFS= read -r line; do
    for ((i = 0; i < ${#line}; i++)); do
      c=${line:i:1}
      case "$c$quoted" in
        '"'*) quoted=$((1 - quoted)) ;;
        ,0) row+=$'\t' ;;
        *) row+=$c ;;
      esac
    done
    if [ "$quoted" -eq 1 ]; then row+=" "; continue; fi
    _shorti_tsv_dashes "$row"
    row=""
  done
}
