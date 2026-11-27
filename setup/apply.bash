#!/usr/bin/env bash
# Add or refresh the shorti block in ~/.bashrc, or remove it with --uninstall.
# No hardcoded paths: the block points at wherever this clone lives, so re-running
# after moving the repo repairs it.

# Backstop for a manual `source setup/apply.bash`: the generated loop already skips
# setup/, and sourcing this by hand must not rewrite ~/.bashrc.
(return 0 2>/dev/null) && return 0

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BASHRC="$HOME/.bashrc"
MARKER_START='# >>> shorti >>>'
MARKER_END='# <<< shorti <<<'

_require_bash() {
  if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 403 )); then
    echo "shorti needs bash 4.3 or newer; this is bash $BASH_VERSION." >&2
    return 1
  fi
  if [ "${SHELL##*/}" != bash ]; then
    echo "shorti loads from ~/.bashrc, but your login shell is '${SHELL:-unset}', not bash." >&2
    return 1
  fi
}

# --follow-symlinks: a dotfile manager's symlinked ~/.bashrc stays a symlink.
_remove_block() {
  [ -f "$BASHRC" ] || return 0
  sed -i --follow-symlinks "/^$MARKER_START\$/,/^$MARKER_END\$/d" "$BASHRC"
}

# Old bash skips loading instead of failing on every command it cannot parse.
_write_block() {
  local root
  printf -v root '%q' "$REPO_ROOT"
  if [ -s "$BASHRC" ] && [ -n "$(tail -n 1 "$BASHRC")" ]; then echo "" >> "$BASHRC"; fi
  cat >> "$BASHRC" <<EOF
$MARKER_START
if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 403 )); then
  for file in $root/*/*.bash; do
    case "\$file" in $root/setup/* | $root/scripts/*) continue ;; esac
    [ -f "\$file" ] && source "\$file"
  done
fi
$MARKER_END
EOF
}

_apply() {
  _require_bash
  _remove_block
  _write_block
  echo "Applied: ~/.bashrc loads $REPO_ROOT/<folder>/*.bash."
  echo "Open a new terminal (or run 'source ~/.bashrc') to use it."
}

_uninstall() {
  if [ ! -f "$BASHRC" ] || ! grep -qxF "$MARKER_START" "$BASHRC"; then
    echo "No shorti block in ~/.bashrc."
    return 0
  fi
  cp "$BASHRC" "$BASHRC.shorti.bak"
  _remove_block
  echo "Removed the shorti block from ~/.bashrc (backup: ~/.bashrc.shorti.bak)."
  echo "Open a new terminal, and delete $REPO_ROOT if you no longer need it."
}

main() {
  case "${1:-}" in
    "")          _apply ;;
    --uninstall) _uninstall ;;
    *)           echo "Usage: setup/apply.bash [--uninstall]" >&2; return 1 ;;
  esac
}

main "$@"
