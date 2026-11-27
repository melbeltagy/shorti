# kubectl shortcuts. Every command works in the current namespace; listing commands take -A for all.

_k_usage() {
  echo "Usage: k $1" >&2
  return 1
}

# Split -A out of the args, wherever it appears: $1 and $2 name the caller's arrays.
_k_scope() {
  local -n _scope="$1" _args="$2"
  shift 2
  local a
  for a in "$@"; do
    if [ "$a" = -A ]; then _scope=(--all-namespaces); else _args+=("$a"); fi
  done
}

_k_get() {
  local scope=() args=() table
  _k_scope scope args "$@"
  set -- "${args[@]}"
  if [ -z "${1:-}" ]; then _k_usage "get <resource> [-A] [pattern ...]"; return 1; fi
  table=$(kubectl get "$1" "${scope[@]}" --output=wide) || return $?
  # Nothing found: kubectl already said so on stderr.
  [ -n "$table" ] || return 0
  _shorti_print_matches "$table" "$1" cat "${@:2}"
}

# The NAME column of the rows of `kubectl get <resource>` matching the patterns.
_k_names() {
  local resource="$1" table rows
  shift
  table=$(kubectl get "$resource") || return 1
  rows=$(_shorti_rows "$table" "$resource" "$@") || return 1
  awk '{print $1}' <<< "$rows"
}

_k_desc() {
  if [ -z "${1:-}" ] || [ -z "${2:-}" ]; then _k_usage "desc <resource> <pattern ...>"; return 1; fi
  local resource="$1" names
  shift
  names=$(_k_names "$resource" "$@") || return 1
  xargs -r kubectl describe "$resource" <<< "$names"
}

_k_del() {
  if [ -z "${1:-}" ] || [ -z "${2:-}" ]; then _k_usage "del <resource> <pattern ...>"; return 1; fi
  local resource="$1" table rows
  shift
  table=$(kubectl get "$resource") || return 1
  rows=$(_shorti_rows "$table" "$resource" "$@") || return 1
  _shorti_confirm_rm "$table" "$resource" "$rows" || return 0
  awk '{print $1}' <<< "$rows" | _shorti_remove "$resource" kubectl delete "$resource"
}

# -f starts from the last 100 lines: following a long-lived pod from the start floods the terminal.
_k_logs() {
  local follow=() container=()
  if [ "${1:-}" = -f ]; then follow=(-f --tail=100); shift; fi
  if [ -z "${1:-}" ]; then _k_usage "logs [-f] <pod> [container]"; return 1; fi
  [ -n "${2:-}" ] && container=(-c "$2")
  kubectl logs "${follow[@]}" "$1" "${container[@]}"
}

# The command always follows `--`, so a container is never mistaken for a command.
_k_exec() {
  if [ -z "${1:-}" ] || [ "$1" = -- ]; then _k_usage "exec <pod> [container] [-- cmd ...]"; return 1; fi
  local pod="$1" container=()
  shift
  if [ -n "${1:-}" ] && [ "$1" != -- ]; then container=(-c "$1"); shift; fi
  case "${1:-}" in
    "") set -- /bin/sh ;;
    --) shift; [ $# -gt 0 ] || set -- /bin/sh ;;
    *) _k_usage "exec <pod> [container] [-- cmd ...]"; return 1 ;;
  esac
  kubectl exec -it "$pod" "${container[@]}" -- "$@"
}

# `k bash` and `k sh`: $1 is the shell.
_k_shell() {
  if [ -z "${2:-}" ]; then _k_usage "$1 <pod> [container]"; return 1; fi
  _k_exec "$2" ${3:+"$3"} -- "/bin/$1"
}

_k_ctx() {
  case "${1:-}" in
    help) _k_ctx_help ;;
    "") kubectl config get-contexts ;;
    *) kubectl config use-context "$1" ;;
  esac
}

_k_top() {
  local scope=() args=() what
  _k_scope scope args "$@"
  set -- "${args[@]}"
  what="${1:-pods}"
  [ $# -gt 0 ] && shift
  case "$what" in
    po | pod | pods) kubectl top pods "${scope[@]}" "$@" ;;
    no | node | nodes) kubectl top nodes "$@" ;;
    *) _k_usage "top [-A] [pods|nodes]"; return 1 ;;
  esac
}

_k_events() {
  local scope=() args=() table
  _k_scope scope args "$@"
  table=$(kubectl get events "${scope[@]}" --sort-by=.lastTimestamp) || return $?
  [ -n "$table" ] || return 0
  _shorti_print_matches "$table" events cat "${args[@]}"
}

_k_restart() {
  if [ -z "${1:-}" ]; then _k_usage "restart <deployment>"; return 1; fi
  kubectl rollout restart deployment "$1"
}

_k_apply() {
  if [ -z "${1:-}" ]; then _k_usage "apply <file>"; return 1; fi
  kubectl apply -f "$1"
}

_k_cp() {
  if [ $# -ne 2 ]; then _k_usage "cp <src> <dest>"; return 1; fi
  kubectl cp "$1" "$2"
}

_k_edit() {
  if [ -z "${1:-}" ] || [ -z "${2:-}" ]; then _k_usage "edit <resource> <name>"; return 1; fi
  kubectl edit "$1" "$2"
}

_k_pf() {
  if [ $# -ne 2 ]; then _k_usage "pf <pod/svc> <local>:<remote>"; return 1; fi
  kubectl port-forward "$1" "$2"
}

# The default `k ls` types, minus any the cluster does not serve (ipaddresses is
# missing on older clusters). api-resources names non-core types as plural.group.
_k_served_types() {
  local -A served=()
  local r t
  while IFS= read -r r; do served[${r%%.*}]=1; done < <(kubectl api-resources -o name)
  for t in namespaces pods ipaddresses services deployments statefulsets ingresses configmaps \
    persistentvolumeclaims persistentvolumes storageclasses endpointslices; do
    if [[ -v served[$t] ]]; then echo "$t"; fi
  done
}

# One `k ls` section per type: a heading, then `k get` for it.
_k_ls_types() {
  local types="$1" t
  shift
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    _shorti_print "**** $t"
    _k_get "$t" "$@"
    echo ""
  done <<< "$types"
}

_k_ls() {
  if [ "${1:-}" = help ]; then _k_ls_help; return; fi
  local scope=() args=() types
  _k_scope scope args "$@"
  set -- "${args[@]}"
  if [ $# -gt 0 ]; then
    types=${1//,/$'\n'}
    shift
  else
    types=$(_k_served_types) || return $?
  fi
  _k_ls_types "$types" "${scope[@]/--all-namespaces/-A}" "$@"
}

_k_ns() {
  case "${1:-}" in
    help) _k_ns_help ;;
    "") _k_ns_current ;;
    *) kubectl config set-context --current --namespace="$1" ;;
  esac
}

_k_ns_current() {
  local ns
  ns=$(kubectl config view --minify -o jsonpath='{..namespace}') || return $?
  echo "${ns:-default}"
}

_k_ls_help() {
  cat <<'EOF'
Usage: k ls [types] [-A] [filter ...]
Commands:
  (no args)           List the common types the cluster serves: namespaces, pods,
                      ipaddresses, services, deployments, statefulsets, ingresses,
                      configmaps, persistentvolumeclaims, persistentvolumes,
                      storageclasses, endpointslices
  <types> [filter]    List the comma-separated types (short names work), keeping
                      rows that match any filter
  -A                  Cover all namespaces instead of the current one

Examples:
  k ls
  k ls -A
  k ls po,svc,deploy web api
EOF
}

_k_ns_help() {
  cat <<'EOF'
Usage: k ns [namespace]
Commands:
  (no args)     Print the current namespace
  <namespace>   Switch the current context to that namespace

Examples:
  k ns
  k ns my-namespace
  k ns default
EOF
}

_k_ctx_help() {
  cat <<'EOF'
Usage: k ctx [context]
Commands:
  (no args)     List contexts, marking the current one
  <context>     Switch to that context

Examples:
  k ctx
  k ctx minikube
EOF
}

_k_help() {
  cat <<'EOF'
Usage: k <command> [args ...]
Commands:
  get <resource> [-A] [pattern ...]     List resources, optionally filtered by patterns
  ls [types] [-A] [filter ...]          List several resource types at once ('k ls help')
  desc <resource> <pattern ...>         Describe the matching resources
  del <resource> <pattern ...>          Delete the matching resources (with confirmation)
  logs [-f] <pod> [container]           Print a pod's logs; -f follows from the last 100 lines
  exec <pod> [container] [-- cmd ...]   Run a command in a pod (default: /bin/sh)
  bash <pod> [container]                Open bash in a pod
  sh <pod> [container]                  Open sh in a pod
  events [-A] [pattern ...]             List events, oldest first, optionally filtered
  top [-A] [pods|nodes]                 Show CPU and memory usage (default: pods)
  restart <deployment>                  Roll-restart a deployment
  apply <file>                          Apply a manifest file
  cp <src> <dest>                       Copy files to or from a pod (pod:path)
  edit <resource> <name>                Edit a resource in your editor
  pf <pod/svc> <local>:<remote>         Forward a local port to a pod or service
  ctx [context]                         List contexts, or switch to one ('k ctx help')
  ns [namespace]                        Print the current namespace, or switch ('k ns help')
  types                                 List the resource types kubectl can list

Every command works in the current namespace; -A covers all namespaces.

Examples:
  k get pods
  k get pods -A web
  k ls po,svc web
  k desc pod web
  k del pod old-job
  k logs -f web-7d9c
  k exec web-7d9c -- env
  k exec web-7d9c sidecar -- ls /tmp
  k bash web-7d9c
  k events -A warning
  k top nodes
  k pf svc/web 8080:80
  k ns my-namespace
EOF
}

function k() {
  if [ -z "${1:-}" ] || [ "$1" = help ]; then _k_help; return; fi
  _shorti_require kubectl || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    get)       _k_get "$@" ;;
    ls)        _k_ls "$@" ;;
    desc)      _k_desc "$@" ;;
    del)       _k_del "$@" ;;
    logs)      _k_logs "$@" ;;
    exec)      _k_exec "$@" ;;
    bash | sh) _k_shell "$CMD" "$@" ;;
    events)    _k_events "$@" ;;
    top)       _k_top "$@" ;;
    restart)   _k_restart "$@" ;;
    apply)     _k_apply "$@" ;;
    cp)        _k_cp "$@" ;;
    edit)      _k_edit "$@" ;;
    pf)        _k_pf "$@" ;;
    ctx)       _k_ctx "$@" ;;
    ns)        _k_ns "$@" ;;
    types)     kubectl api-resources --verbs=list ;;
    *)         echo "Unknown command: $CMD" >&2; echo "" >&2; _k_help >&2; return 1 ;;
  esac
}
