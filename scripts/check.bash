#!/usr/bin/env bash
# Repo checks, run by CI and before every commit: shellcheck, a clean load of every
# helper file, `<cmd> help` for every command, and the `shorti` list matching them.

# Backstop: ~/.bashrc blocks written before scripts/ existed would source this file.
(return 0 2>/dev/null) && return 0

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILED=0

_fail() {
  echo "FAIL: $*" >&2
  FAILED=1
}

_helper_files() {
  local f
  for f in "$ROOT"/*/*.bash; do
    case "$f" in "$ROOT"/setup/* | "$ROOT"/scripts/*) continue ;; esac
    echo "$f"
  done
}

# Run $1 in a fresh bash that has sourced every helper file, as ~/.bashrc does.
_in_shorti() {
  local f load=""
  while IFS= read -r f; do printf -v load '%ssource %q\n' "$load" "$f"; done < <(_helper_files)
  bash --norc --noprofile -c "$load$1" </dev/null
}

# Dispatcher functions plus the tool aliases (g, gw); aliases.bash's ll/cls/o are not commands.
_commands() {
  local files
  mapfile -t files < <(_helper_files)
  grep -hoE '^function [a-z]+' "${files[@]}" | cut -d' ' -f2 | grep -vx shorti
  grep -hoE '^alias [a-z]+=' "${files[@]/*shell\/aliases.bash/}" 2>/dev/null | cut -d' ' -f2 | tr -d '='
}

_check_shellcheck() {
  shellcheck --shell=bash --external-sources --severity=warning "$ROOT"/*/*.bash "$ROOT"/install.bash ||
    _fail "shellcheck"
}

_check_load() {
  local err
  err=$(_in_shorti ':' 2>&1 >/dev/null)
  [ -z "$err" ] || _fail "loading the helpers printed errors:"$'\n'"$err"
}

# Help runs before any tool check, so this needs none of docker, lxc, kubectl, ...
_check_help() {
  local cmd out
  for cmd in $(_commands | sort -u); do
    [ "$(_in_shorti "type -t $cmd")" = function ] || continue
    out=$(_in_shorti "$cmd help" 2>&1) || { _fail "'$cmd help' exited non-zero"; continue; }
    [ -n "$out" ] || _fail "'$cmd help' printed nothing"
  done
}

_check_registry() {
  local listed defined
  listed=$(_in_shorti shorti | awk '/^  [a-z]+ / {print $1}' | sort -u)
  defined=$(_commands | sort -u)
  [ "$listed" = "$defined" ] && return 0
  _fail "the shorti list and the defined commands differ (< listed only, > defined only):"$'\n'"$(diff <(echo "$listed") <(echo "$defined") | grep '^[<>]')"
}

_check_shellcheck
_check_load
_check_help
_check_registry
[ "$FAILED" -eq 0 ] && echo "All checks passed."
exit "$FAILED"
