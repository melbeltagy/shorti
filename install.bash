#!/usr/bin/env bash
# Bootstrap shorti: clone (or update) the repo, then run apply.bash.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/melbeltagy/shorti/main/install.bash | bash
#
# Optional env vars:
#   SHORTI_DIR   Clone location (default: ~/shorti)
#   SHORTI_REPO  Repo URL       (default: https://github.com/melbeltagy/shorti)

set -e

# Everything runs from main, called on the last line: a download cut off midway
# defines nothing callable, so `curl | bash` cannot run half a script.
main() {
  local repo_url="${SHORTI_REPO:-https://github.com/melbeltagy/shorti}"
  local install_dir="${SHORTI_DIR:-$HOME/shorti}"

  if ! command -v git >/dev/null 2>&1; then
    echo "Error: git is required but not installed." >&2
    exit 1
  fi

  if [ -d "$install_dir/.git" ]; then
    echo "shorti already installed at $install_dir. Updating..."
    git -C "$install_dir" pull --ff-only
  else
    echo "Cloning shorti to $install_dir ..."
    git clone "$repo_url" "$install_dir"
  fi

  bash "$install_dir/setup/apply.bash"
}

main "$@"
