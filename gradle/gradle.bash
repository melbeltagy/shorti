# Gradle shortcuts: `gw` is the project's own wrapper, `gwu` updates Gradle and the wrapper.

alias gw=./gradlew

_gwu_require() {
  [ -x ./gradlew ] && return 0
  echo "shorti: no executable ./gradlew in $PWD." >&2
  return 1
}

# The first run executes on the old Gradle and only rewrites the properties.
# The second executes on the new Gradle, which regenerates gradlew and the jar.
_gwu_run() {
  local version="${1:-latest}"
  _shorti_print "**** Pointing the wrapper at Gradle $version..."
  ./gradlew wrapper --gradle-version "$version" || return $?
  _shorti_print "**** Regenerating the wrapper with the new Gradle..."
  ./gradlew wrapper --gradle-version "$version" || return $?
  ./gradlew --version
}

_gwu_help() {
  cat <<'EOF'
Usage: gwu [version | help]
Commands:
  (none)      Update Gradle and the wrapper files to the latest release
  <version>   Update Gradle and the wrapper files to that version
  help        Show this help

Examples:
  gwu
  gwu 9.2.1
EOF
}

function gwu() {
  if [ "$1" == "help" ]; then _gwu_help; return; fi
  _gwu_require || return $?
  if [ $# -gt 1 ]; then
    echo "Unknown argument: $2" >&2; echo "" >&2; _gwu_help >&2; return 1
  fi
  _gwu_run "$@"
}
