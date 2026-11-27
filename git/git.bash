# Git shortcuts: `g` is plain git, `gg` deletes local branches whose remote is gone.

alias g=git

# Local branches whose upstream git marks [gone] once `fetch --prune` drops it.
_gg_gone() {
  git for-each-ref --format='%(refname:short)%09%(upstream:track)' refs/heads |
    awk -F'\t' '$2 == "[gone]" {print $1}'
}

# git refuses to delete the checked-out branch, so leave it out and say so.
_gg_deletable() {
  local current
  current=$(git branch --show-current)
  if [ -n "$current" ] && grep -qxF -- "$current" <<< "$1"; then
    echo "Skipping $current: it is checked out." >&2
  fi
  grep -vxF -- "$current" <<< "$1"
}

# -D, not -d: a squash- or rebase-merged branch never counts as merged, so -d
# would refuse nearly every branch this finds.
_gg_run() {
  git fetch --prune || return $?
  local branches
  branches=$(_gg_deletable "$(_gg_gone)")
  if [ -z "$branches" ]; then
    echo "No local branches with a gone upstream."
    return 0
  fi
  echo "Deleting $(grep -c . <<< "$branches") local branches whose upstream is gone:"
  echo "$branches"
  _shorti_confirm || return 0
  xargs -r git branch -D <<< "$branches"
}

_gg_help() {
  cat <<'EOF'
Usage: gg [help]
Commands:
  (none)   Fetch with --prune, then delete local branches whose upstream
           is gone ([gone] in 'git branch -vv'), after confirmation
  help     Show this help

Examples:
  gg
EOF
}

function gg() {
  if [ "$1" == "help" ]; then _gg_help; return; fi
  _shorti_require git || return $?
  if [ $# -gt 0 ]; then
    echo "Unknown argument: $1" >&2; echo "" >&2; _gg_help >&2; return 1
  fi
  _gg_run
}
