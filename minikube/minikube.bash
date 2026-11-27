# minikube helpers: driving the local cluster, plus updating the binary itself.

_mk_arch() {
  case "$(uname -m)" in
    x86_64)          echo amd64 ;;
    aarch64 | arm64) echo arm64 ;;
    *) echo "shorti: no minikube release for $(uname -m)." >&2; return 1 ;;
  esac
}

_mk_latest() {
  minikube update-check 2>/dev/null | awk '/^LatestVersion:/ {print $2}'
}

_mk_ver() {
  local latest
  latest=$(_mk_latest)
  { printf 'CURRENT\tLATEST\n'
    printf '%s\t%s\n' "$(minikube version --short)" "${latest:-unknown}"
  } | column -t -s $'\t'
}

# MINIKUBE_HOME names the parent of .minikube, unless it already ends in it.
# Same rule minikube applies, so both spellings find the same state.
_mk_home() {
  local home="${MINIKUBE_HOME:-$HOME}"
  case "$home" in */.minikube) echo "$home" ;; *) echo "$home/.minikube" ;; esac
}

_mk_profile() {
  minikube profile 2>/dev/null | awk '{print $NF}'
}

# The profile's own config carries its Kubernetes version: `minikube status`
# reports health without a version, and `profile list` draws a colored table.
_mk_cluster_version() {
  local config
  config="$(_mk_home)/profiles/$1/config.json"
  [ -r "$config" ] || return 0
  grep -o '"KubernetesVersion": *"[^"]*"' "$config" | head -1 | cut -d'"' -f4
}

# 'stable' and 'latest' are compiled into the binary, and the start help is
# where it prints what they currently point at. No network needed.
_mk_alias_version() {
  minikube start --help 2>/dev/null | grep -o "'$1' for v[^,)]*" | cut -d' ' -f3
}

_mk_kver() {
  local profile cluster
  profile="${1:-$(_mk_profile)}"
  cluster=$(_mk_cluster_version "$profile")
  { printf 'PROFILE\tCLUSTER\tSTABLE\tLATEST\n'
    printf '%s\t%s\t%s\t%s\n' "$profile" "${cluster:-none}" \
      "$(_mk_alias_version stable)" "$(_mk_alias_version latest)"
  } | column -t -s $'\t'
}

# A leading dash means the version was left out and the rest are start flags.
_mk_kup() {
  local version=stable
  case "$1" in -*) ;; ?*) version="$1"; shift ;; esac
  minikube start --kubernetes-version="$version" "$@"
}

# A deb or snap install belongs to its package manager: overwriting the binary
# by hand leaves the package database claiming a version that is no longer there.
_mk_target() {
  local path
  path=$(command -v minikube)
  case "$path" in
    /usr/bin/* | /snap/*)
      echo "shorti: minikube at $path is package-managed; update it with its package manager." >&2
      return 1
      ;;
    *) echo "$path" ;;
  esac
}

# Each release publishes <binary>.sha256 holding just the hash:
# a download that does not match it is never installed.
_mk_fetch() {
  local arch url sum
  arch=$(_mk_arch) || return 1
  url="https://storage.googleapis.com/minikube/releases/$1/minikube-linux-$arch"
  curl -fsSL -o "$2" "$url" || return $?
  sum=$(curl -fsSL "$url.sha256") || return $?
  echo "${sum%%[[:space:]]*}  $2" | sha256sum --check --quiet --strict
}

_mk_place() {
  local dir="${2%/*}"
  if [ -w "$dir" ]; then
    install "$1" "$2"
  else
    sudo install "$1" "$2"
  fi
}

# The download goes to a temp dir: an interrupted fetch never lands next to the
# binary, and nothing is left behind in the working directory either way.
_mk_install() {
  local target tmp status
  target=$(_mk_target) || return 1
  tmp=$(mktemp -d) || return 1
  _mk_fetch "$1" "$tmp/minikube" && _mk_place "$tmp/minikube" "$target"
  status=$?
  rm -rf "$tmp"
  return $status
}

_mk_update() {
  local current latest
  current=$(minikube version --short)
  latest=$(_mk_latest)
  if [ -z "$latest" ]; then
    echo "shorti: could not read the latest minikube version." >&2
    return 1
  fi
  if [ "$current" = "$latest" ]; then
    echo "minikube $current is the latest."
    return 0
  fi
  _shorti_confirm "Update minikube $current to $latest?" || return 0
  _mk_install "$latest" || return 1
  minikube version --short
}

# Defaults to the active profile, like `mk kver`.
_mk_rm() {
  local profile="${1:-$(_mk_profile)}"
  profile=${profile:-minikube}
  _shorti_confirm "Delete the '$profile' cluster and everything in it?" || return 0
  minikube delete --profile "$profile"
}

_mk_help() {
  cat <<'EOF'
Usage: mk <command> [args ...]
Commands:
  up                 Start the local cluster
  kup [version]      Start or upgrade the cluster on a Kubernetes version
                     (v1.34.0, 'stable', 'latest'; default: stable)
  down               Stop the cluster, keeping its data
  status             Show cluster, node and kubelet status
  ls                 List profiles (clusters) with their driver and state
  ip                 Print the cluster IP
  dash               Open the Kubernetes dashboard in a browser
  ssh [cmd ...]      Open a shell on the cluster node, or run one command there
  addons <args ...>  List, enable or disable minikube addons
  ver                Show the installed version next to the latest released one
  kver [profile]     Show the cluster's Kubernetes version next to 'stable'
                     and 'latest' (default: the active profile)
  update             Replace the binary with the latest release, if newer [sudo]
  rm [profile]       Delete a cluster and its data (default: the active profile)

Anything after the command goes to minikube unchanged, except for 'ver',
'kver', 'update' and 'rm', which take only what is shown above.
[sudo] needs root; 'ver' and 'kver' change nothing.

Examples:
  mk up
  mk up --driver=docker --cpus=4 --memory=4g
  mk down
  mk status
  mk ssh
  mk ssh docker ps
  mk addons enable metrics-server
  mk kup
  mk kup v1.34.0
  mk ver
  mk kver
  mk update
  mk rm
EOF
}

function mk() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _mk_help; return; fi
  _shorti_require minikube || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    up)     minikube start "$@" ;;
    kup)    _mk_kup "$@" ;;
    down)   minikube stop "$@" ;;
    status) minikube status "$@" ;;
    ls)     minikube profile list "$@" ;;
    ip)     minikube ip "$@" ;;
    dash)   minikube dashboard "$@" ;;
    ssh)    minikube ssh "$@" ;;
    addons) minikube addons "$@" ;;
    ver)    _mk_ver ;;
    kver)   _mk_kver "$@" ;;
    update) _mk_update ;;
    rm)     _mk_rm "$@" ;;
    *)      echo "Unknown command: $CMD" >&2; echo "" >&2; _mk_help >&2; return 1 ;;
  esac
}
