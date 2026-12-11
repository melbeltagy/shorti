# pkgup: apt, snap and Claude Code updates in one go, stopping at the first step that fails.

# `upgrade`, not `full-upgrade`: with -y in play we don't want removals unprompted.
# `clean`, not `autoclean`: autoclean only drops .debs the repos no longer carry.
_pkgup_apt() {
  _shorti_print "**** Updating package lists..."
  sudo apt update || return $?
  _shorti_print "**** Upgrading installed packages..."
  sudo apt upgrade -y || return $?
  _shorti_print "**** Removing unnecessary packages..."
  sudo apt autoremove --purge -y || return $?
  _shorti_print "**** Cleaning apt cache..."
  sudo apt clean
}

# snapd is optional: skip rather than fail when it is absent.
_pkgup_snap() {
  _shorti_require snap 2>/dev/null || return 0
  _shorti_print "**** Refreshing snaps..."
  _sn_refresh || return $?
  _shorti_print "**** Removing disabled snap revisions, orphans, and cached downloads..."
  _sn_clean
}

# Claude Code is optional too; it updates itself, so no sudo.
_pkgup_claude() {
  _shorti_require claude 2>/dev/null || return 0
  _shorti_print "**** Updating Claude Code..."
  claude update
}

_pkgup_reboot_check() {
  [ -f /var/run/reboot-required ] || return 0
  _shorti_print "**** Reboot required."
  if [ -r /var/run/reboot-required.pkgs ]; then sort -u /var/run/reboot-required.pkgs; fi
}

_pkgup_run() {
  _pkgup_apt || return $?
  _pkgup_snap || return $?
  _pkgup_claude || return $?
  _shorti_print "**** System update complete."
  _pkgup_reboot_check
}

_pkgup_help() {
  cat <<'EOF'
Usage: pkgup [help]
Commands:
  (none)   Update apt packages, then snaps and Claude Code when installed   [sudo]
           (apt update, upgrade, autoremove --purge, clean, then
           snap refresh and 'sn clean', which asks before each stage,
           then 'claude update')
  help     Show this help

Stops at the first step that fails. [sudo] needs root.

Examples:
  pkgup
EOF
}

function pkgup() {
  if [ "$1" == "help" ]; then _pkgup_help; return; fi
  _shorti_require apt || return $?
  if [ $# -gt 0 ]; then
    echo "Unknown argument: $1" >&2; echo "" >&2; _pkgup_help >&2; return 1
  fi
  _pkgup_run
}
