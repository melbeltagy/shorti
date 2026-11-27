# Docker compose management function

# Resolve profile-name patterns against `docker compose config --profiles`.
# Appends '--profile <name>' pairs to DC_PROFILE_FLAGS.
# Returns 1 if patterns were given but matched nothing.
_dc_resolve_profiles() {
  [ $# -eq 0 ] && return 0
  local PATTERN p
  PATTERN="$(IFS="|"; echo "$*")"
  local matched=()
  mapfile -t matched < <(docker compose config --profiles 2>/dev/null | grep -E "$PATTERN")
  if [ ${#matched[@]} -eq 0 ]; then
    echo "No profiles match pattern: $*" >&2
    return 1
  fi
  for p in "${matched[@]}"; do
    DC_PROFILE_FLAGS+=(--profile "$p")
  done
}

# --profile for every profile in the compose file, one word per line.
_dc_all_profile_flags() {
  local p
  while IFS= read -r p; do
    [ -n "$p" ] && printf -- '--profile\n%s\n' "$p"
  done < <(docker compose config --profiles 2>/dev/null)
}

# Resolve service-name patterns against `docker compose config --services`.
# Within the given profiles, else across all of them: compose starts a service
# named on the command line even when its profile is not enabled.
# Sets DC_SERVICES to the matches. Returns 1 if patterns were given but matched nothing.
_dc_resolve_services() {
  [ $# -eq 0 ] && return 0
  local PATTERN scope=("${DC_PROFILE_FLAGS[@]}")
  PATTERN="$(IFS="|"; echo "$*")"
  [ ${#scope[@]} -eq 0 ] && mapfile -t scope < <(_dc_all_profile_flags)
  mapfile -t DC_SERVICES < <(docker compose "${scope[@]}" config --services 2>/dev/null | grep -E "$PATTERN")
  if [ ${#DC_SERVICES[@]} -eq 0 ]; then
    echo "No services match pattern: $*" >&2
    return 1
  fi
}

# The lookups below hide compose's stderr, so a broken compose file (missing
# required variable, bad YAML) would look like an empty one. Surface it once instead.
_dc_check() {
  local err
  err=$(docker compose config -q 2>&1) && return 0
  echo "$err" >&2
  return 1
}

# Parse args into profile flags and service names.
# Args starting with ':' are profile-name patterns (e.g., :dev matches any
# profile whose name contains 'dev'). Other args are service-name patterns.
# Both are regex, combined with '|'.
# Sets globals: DC_PROFILE_FLAGS (array), DC_SERVICES (array).
# Returns 1 if any pattern group was given but matched nothing.
_dc_parse() {
  DC_PROFILE_FLAGS=()
  DC_SERVICES=()
  [ $# -gt 0 ] && { _dc_check || return 1; }
  local PROFILE_PATTERNS=()
  local SERVICE_PATTERNS=()
  for arg in "$@"; do
    if [[ "$arg" == :* ]]; then
      PROFILE_PATTERNS+=("${arg#:}")
    else
      SERVICE_PATTERNS+=("$arg")
    fi
  done
  _dc_resolve_profiles "${PROFILE_PATTERNS[@]}" || return 1
  _dc_resolve_services "${SERVICE_PATTERNS[@]}" || return 1
}

# The parsed scope, for the status line. Without service patterns compose acts on
# the services that have no profile, plus those of each profile passed.
_dc_scope_desc() {
  if [ ${#DC_SERVICES[@]} -gt 0 ]; then
    echo "service(s): ${DC_SERVICES[*]}"
  elif [ ${#DC_PROFILE_FLAGS[@]} -gt 0 ]; then
    echo "services without a profile, plus profile(s): $(_dc_profile_names)"
  else
    echo "services without a profile"
  fi
}

# Every second word of DC_PROFILE_FLAGS ("--profile a --profile b" -> "a b").
_dc_profile_names() {
  local i names=()
  for ((i = 1; i < ${#DC_PROFILE_FLAGS[@]}; i += 2)); do names+=("${DC_PROFILE_FLAGS[i]}"); done
  echo "${names[*]}"
}

_dc_up() {
  _dc_parse "$@" || return 1
  echo "Starting $(_dc_scope_desc) (detached)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" up -d "${DC_SERVICES[@]}"
}

_dc_stop() {
  _dc_parse "$@" || return 1
  echo "Stopping $(_dc_scope_desc)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" stop "${DC_SERVICES[@]}"
}

# -v deletes the project's volumes and their data, so ask first.
_dc_down() {
  _dc_parse "$@" || return 1
  echo "Taking down $(_dc_scope_desc) and removing their volumes."
  _shorti_confirm || return 0
  docker compose "${DC_PROFILE_FLAGS[@]}" down -v "${DC_SERVICES[@]}"
}

_dc_pull() {
  _dc_parse "$@" || return 1
  echo "Pulling images for $(_dc_scope_desc)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" pull "${DC_SERVICES[@]}"
}

_dc_build() {
  _dc_parse "$@" || return 1
  echo "Building images for $(_dc_scope_desc)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" build "${DC_SERVICES[@]}"
}

_dc_logs() {
  _dc_parse "$@" || return 1
  echo "Showing logs for $(_dc_scope_desc)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" logs "${DC_SERVICES[@]}"
}

_dc_tail() {
  _dc_parse "$@" || return 1
  echo "Tailing logs for $(_dc_scope_desc)..."
  docker compose "${DC_PROFILE_FLAGS[@]}" logs -f "${DC_SERVICES[@]}"
}

# Fill the named map with "profile,profile" per service, for the profiles in $2.
# Compose has no flat query for this, so diff each profile's services against the profile-less ones.
_dc_map_profiles() {
  local -n _map="$1"
  local -A base=()
  local s p
  while IFS= read -r s; do [ -n "$s" ] && base[$s]=1; done < <(docker compose config --services 2>/dev/null)
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    while IFS= read -r s; do
      { [ -z "$s" ] || [[ -v base[$s] ]]; } && continue
      _map[$s]="${_map[$s]:+${_map[$s]},}$p"
    done < <(docker compose --profile "$p" config --services 2>/dev/null)
  done <<< "$2"
}

# The compose project name (first line of `docker compose config`), used to match
# volumes and networks back to their declared names via compose labels.
_dc_project() {
  docker compose config 2>/dev/null | sed -n 's/^name: *//p;q'
}

# The declared name for a docker object with these labels: its compose label ($3)
# when it belongs to project $2, else the docker name itself (external objects).
_dc_declared_name() {
  local name="$1" project="$2" key="$3" labels=",$4,"
  if [[ "$labels" == *",com.docker.compose.project=$project,"* && "$labels" =~ ,com\.docker\.compose\.$key=([^,]*), ]]; then
    echo "${BASH_REMATCH[1]}"
  else
    echo "$name"
  fi
}

# Fill the named map with declared volume name -> disk usage.
_dc_volume_sizes() {
  local -n _sizes="$1"
  local vname vsize vlabels
  while IFS='|' read -r vname vsize vlabels; do
    [ -z "$vname" ] && continue
    _sizes["$(_dc_declared_name "$vname" "$2" volume "$vlabels")"]="$vsize"
  done < <(docker system df -v --format '{{range .Volumes}}{{.Name}}|{{.Size}}|{{.Labels}}\n{{end}}' 2>/dev/null)
}

# Fill the named map with the declared names of existing networks.
_dc_network_names() {
  local -n _nets="$1"
  local nname nlabels
  while IFS='|' read -r nname nlabels; do
    [ -z "$nname" ] && continue
    _nets["$(_dc_declared_name "$nname" "$2" network "$nlabels")"]=1
  done < <(docker network ls --format '{{.Name}}|{{.Labels}}' 2>/dev/null)
}

# Fill the named map with "running" or "stopped" per service of project $2 that has a
# container: running when any runs, stopped when all exited, crashed or were only created.
_dc_service_states() {
  local -n _states="$1"
  local svc state
  while read -r svc state; do
    [ -z "$svc" ] && continue
    if [ "$state" = running ]; then _states[$svc]=running; else _states[$svc]=${_states[$svc]:-stopped}; fi
  done < <(docker ps -a --filter "label=com.docker.compose.project=$2" --format '{{.Label "com.docker.compose.service"}} {{.State}}')
}

# Volumes or networks ($1) of project $2 that the file no longer declares ($3, one per line):
# leftovers of removed or renamed entries, which `dc down -v` no longer knows about.
_dc_orphans() {
  docker "$1" ls --filter "label=com.docker.compose.project=$2" --format "{{.Label \"com.docker.compose.$1\"}}" |
    grep -vxFf <(printf '%s\n' "$3")
}

# Facts `dc ls` needs from the canonical YAML `docker compose config` prints (two-space
# indents, one key or list item per line), as tab-separated lines:
#   link   <service> network|volume|config|secret|container|image|build <name>   (network_mode shows as mode:<value>)
#   source config|secret <name> <file path, env VAR, inline or external>
_dc_model() {
  local line top="" item="" key="" type=""
  while IFS= read -r line; do
    case "$line" in
      [a-z]*)              top=${line%%:*} ;;
      "  "[!\ ]*)          item=${line:2}; item=${item%%:*} ;;
      "    network_mode: "*) [ "$top" = services ] && _dc_model_link "$item" network "mode:${line#*: }" ;;
      "    container_name: "*) [ "$top" = services ] && _dc_model_link "$item" container "${line#*: }" ;;
      "    image: "*)        [ "$top" = services ] && _dc_model_link "$item" image "${line#*: }" ;;
      "    build:")          key=build; [ "$top" = services ] && _dc_model_link "$item" build build ;;
      "    "[!\ ]*)        key=${line:4}; key=${key%%:*}; _dc_model_source "$top" "$item" "${line:4}" ;;
      "      - type: "*)   type=${line#*: } ;;
      "      - source: "*) [ "$top" = services ] && _dc_model_link "$item" "${key%s}" "${line#*: }" ;;
      "        source: "*) [ "$top/$key/$type" = services/volumes/volume ] && _dc_model_link "$item" volume "${line#*: }" ;;
      "      "[!\ -]*)     [ "$top/$key" = services/networks ] && _dc_model_link "$item" network "${line:6}" ;;
    esac
  done
}

# "back: null" and "back:" (a block follows) are both the network "back".
_dc_model_link() {
  local name=${3%%: *}
  printf 'link\t%s\t%s\t%s\n' "$1" "$2" "${name%:}"
}

# Where a top-level config or secret comes from. Never its content: secrets stay secret.
_dc_model_source() {
  local from
  case "$1/$3" in
    configs/file:* | secrets/file:*)               from=${3#file: } ;;
    configs/environment:* | secrets/environment:*) from="env ${3#environment: }" ;;
    configs/content:*)                             from=inline ;;
    configs/external:* | secrets/external:*)       from=external ;;
    *) return 0 ;;
  esac
  [[ $from == "$PWD"/* ]] && from="./${from#"$PWD"/}"
  printf 'source\t%s\t%s\t%s\n' "${1%s}" "$2" "$from"
}

# Fill the named map from the model's ($4) links of kind $2, keyed by service with
# the names joined as value when $3 is "service", else keyed by name with the services.
_dc_link_map() {
  local -n _links="$1"
  local tag svc kind name key val
  while IFS=$'\t' read -r tag svc kind name; do
    [ "$tag/$kind" = "link/$2" ] || continue
    if [ "$3" = service ]; then key=$svc val=$name; else key=$name val=$svc; fi
    _links[$key]="${_links[$key]:+${_links[$key]},}$val"
  done <<< "$4"
}

# `dc ls` rows, tab-separated with the type first, "-" where a value is missing.
_dc_service_rows() {
  local -n _profiles="$3" _up="$4"
  local -A nets=() containers=() images=() builds=()
  local s state image
  _dc_link_map nets network service "$2"
  _dc_link_map containers container service "$2"
  _dc_link_map images image service "$2"
  _dc_link_map builds build service "$2"
  while IFS= read -r s; do
    [ -z "$s" ] && continue
    state=${_up[$s]:-not running}
    # A build-only service has no image name until compose builds it. Digest pins
    # (@sha256:...) are dropped: they would make the column wider than the terminal.
    image=${images[$s]:-${builds[$s]:--}}
    printf 'service\t%s\t%s\t%s\t%s\t%s\t%s\n' "$s" "${containers[$s]:--}" "${image%@sha256:*}" "$state" "${_profiles[$s]:--}" "${nets[$s]:--}"
  done <<< "$1"
}

_dc_volume_rows() {
  local -n _created="$3"
  local -A users=()
  local v state
  _dc_link_map users volume name "$2"
  while IFS= read -r v; do
    [ -z "$v" ] && continue
    state="not created"
    [[ -v _created[$v] ]] && state=created
    printf 'volume\t%s\t%s\t%s\t%s\n' "$v" "$state" "${_created[$v]:--}" "${users[$v]:--}"
  done <<< "$1"
  while IFS= read -r v; do
    [ -n "$v" ] && printf 'volume\t%s\torphan\t%s\t-\n' "$v" "${_created[$v]:--}"
  done < <(_dc_orphans volume "$4" "$1")
}

_dc_network_rows() {
  local -n _exists="$2"
  local n state
  while IFS= read -r n; do
    [ -z "$n" ] && continue
    state="not created"
    [[ -v _exists[$n] ]] && state=created
    printf 'network\t%s\t%s\n' "$n" "$state"
  done <<< "$1"
  while IFS= read -r n; do
    [ -n "$n" ] && printf 'network\t%s\torphan\n' "$n"
  done < <(_dc_orphans network "$3" "$1")
}

# Configs or secrets ($1) with their state, source and the services using them.
# Only a file source has a state: compose mounts it at start, so a missing one fails `up`.
_dc_source_rows() {
  local -A users=()
  local tag kind name from state
  _dc_link_map users "$1" name "$2"
  while IFS=$'\t' read -r tag kind name from; do
    [ "$tag/$kind" = "source/$1" ] || continue
    state="-"
    if [[ $from == [./]* ]]; then state=missing; [ -e "$from" ] && state=present; fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$name" "$state" "$from" "${users[$name]:--}"
  done <<< "$2" | sort -t$'\t' -k2,2
}

# Variable names declared in .env, never their values.
_dc_env_names() {
  [ -r .env ] || return 0
  grep -oE '^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*=' .env | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//; s/=$//'
}

# name <TAB> default <TAB> required for each ${VAR} the file uses, from compose's own list.
# "-" for no default: `read` would merge two tabs around an empty field.
_dc_used_variables() {
  local line name="" default=""
  while IFS= read -r line; do
    case "$line" in
      [A-Za-z_]*:)            name=${line%:} ;;
      "    defaultvalue: "*)  default=${line#*: }; default=${default#\"}; default=${default%\"} ;;
      "    required: "*)      printf '%s\t%s\t%s\n' "$name" "${default:--}" "${line#*: }" ;;
    esac
  done < <(docker compose config --variables --format yaml 2>/dev/null)
}

# Where a variable's value comes from, in compose's order: the exported environment
# wins over .env, which wins over the file's default. Args: name, in .env (1/0),
# used (1/0), default ("-" for none). A required one with no value never gets here:
# compose refuses the whole file, and `dc ls` shows that error.
_dc_variable_state() {
  if [ "$3" = 0 ]; then echo unused
  elif printenv "$1" >/dev/null; then echo environment
  elif [ "$2" = 1 ]; then echo .env
  elif [ "$4" != - ]; then echo default
  else echo empty
  fi
}

# Every variable in .env or used by the file, with its state and the file's default.
_dc_variable_rows() {
  local -A in_env=() defaults=() required=()
  local name default req
  while IFS= read -r name; do [ -n "$name" ] && in_env[$name]=1; done < <(_dc_env_names)
  while IFS=$'\t' read -r name default req; do
    [ -n "$name" ] && defaults[$name]=$default && required[$name]=$req
  done < <(_dc_used_variables)
  while IFS= read -r name; do
    [ -z "$name" ] && continue
    printf 'variable\t%s\t%s\t%s\n' "$name" \
      "$(_dc_variable_state "$name" "${in_env[$name]:-0}" "$([[ -v required[$name] ]] && echo 1 || echo 0)" "${defaults[$name]:--}")" \
      "${defaults[$name]:--}"
  done < <(printf '%s\n' "${!in_env[@]}" "${!required[@]}" | sort -u)
}

# Every profile is activated so profile-gated services and what they use are listed too.
_dc_rows() {
  local profiles project model flags=()
  mapfile -t flags < <(_dc_all_profile_flags)
  profiles=$(docker compose config --profiles 2>/dev/null)
  project=$(_dc_project)
  model=$(docker compose "${flags[@]}" config 2>/dev/null | _dc_model)
  # shellcheck disable=SC2034  # filled and read through namerefs.
  local -A svc_profiles=() svc_states=() volume_size=() network_exists=()
  _dc_map_profiles svc_profiles "$profiles"
  _dc_service_states svc_states "$project"
  _dc_volume_sizes volume_size "$project"
  _dc_network_names network_exists "$project"
  _dc_service_rows "$(docker compose "${flags[@]}" config --services 2>/dev/null | sort)" "$model" svc_profiles svc_states
  _dc_volume_rows "$(docker compose "${flags[@]}" config --volumes 2>/dev/null | sort)" "$model" volume_size "$project"
  _dc_network_rows "$(docker compose "${flags[@]}" config --networks 2>/dev/null | sort)" network_exists "$project"
  _dc_source_rows config "$model"
  _dc_source_rows secret "$model"
  _dc_variable_rows
}

# Green running or created, yellow stopped or orphan, red not running or not created.
# Skipped when piped so grep sees plain text.
_dc_color_rows() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} / (stopped|orphan)( |$)/ {print "\033[33m" $0 "\033[0m"; next} / not (running|created)( |$)/ {print "\033[31m" $0 "\033[0m"; next} {print "\033[32m" $0 "\033[0m"}'
}

# Variables by state: green set, yellow unused or empty, plain on the file's default.
_dc_color_variables() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} $2 == ".env" || $2 == "environment" {print "\033[32m" $0 "\033[0m"; next} $2 == "unused" || $2 == "empty" {print "\033[33m" $0 "\033[0m"; next} 1'
}

# Green present, red missing, plain when the source has no state. Skipped when piped.
_dc_color_sources() {
  if [ ! -t 1 ]; then
    cat
    return
  fi
  awk 'NR == 1 {print; next} $2 == "missing" {print "\033[31m" $0 "\033[0m"; next} $2 == "present" {print "\033[32m" $0 "\033[0m"; next} 1'
}

# A `dc ls` section title, bold on a terminal.
_dc_title() {
  if [ -t 1 ]; then printf '\033[1m%s:\033[0m\n' "$1"; else echo "$1:"; fi
}

# One `dc ls` section: a blank line, "$1:", then, indented, a table of the rows in $2
# matching the patterns ($3 is its header, $4 an awk program picking that type's
# columns, $5 the colorizer), or "(none)".
_dc_section() {
  local title="$1" rows="$2" header="$3" pick="$4" colorize="$5" table matched
  shift 5
  echo ""
  _dc_title "$title"
  table=$({ printf '%s\n' "$header"; awk -F'\t' -v OFS='\t' "$pick" <<< "$rows"; } | column -t -s $'\t')
  matched=$(_shorti_match "$table" "$@")
  if [ -z "$matched" ]; then echo "  (none)"; return 0; fi
  { head -n 1 <<< "$table"; echo "$matched"; } | sed 's/^/  /' | "$colorize"
}

# Whether the rows hold any of type $1: optional sections are left out when not.
_dc_has() {
  grep -q "^$1"$'\t' <<< "$2"
}

# "Project: <name>", the name compose labels this project's containers, volumes and networks with.
_dc_project_line() {
  if [ -t 1 ]; then printf '\033[1mProject:\033[0m \033[33m%s\033[0m\n' "$(_dc_project)"; else echo "Project: $(_dc_project)"; fi
}

# "Profiles:" then one indented line per profile matching the patterns, yellow on a terminal.
_dc_profiles_section() {
  local profiles p
  profiles=$(docker compose config --profiles 2>/dev/null)
  [ $# -gt 0 ] && profiles=$(grep -E "$(IFS="|"; echo "$*")" <<< "$profiles")
  _dc_title Profiles
  [ -n "$profiles" ] || { echo "  (none)"; return 0; }
  while IFS= read -r p; do
    if [ -t 1 ]; then printf '  \033[33m%s\033[0m\n' "$p"; else echo "  $p"; fi
  done <<< "$profiles"
}

_dc_ls() {
  _dc_check || return 1
  local rows
  rows=$(_dc_rows)
  _dc_project_line
  _dc_profiles_section "$@"
  _dc_has variable "$rows" && _dc_section Variables "$rows" $'NAME\tSTATE\tDEFAULT' '$1 == "variable" {print $2, $3, $4}' _dc_color_variables "$@"
  _dc_section Services "$rows" $'NAME\tCONTAINER\tIMAGE\tSTATE\tPROFILES\tNETWORKS' '$1 == "service" {print $2, $3, $4, $5, $6, $7}' _dc_color_rows "$@"
  _dc_section Volumes "$rows" $'NAME\tSTATE\tSIZE\tSERVICES' '$1 == "volume" {print $2, $3, $4, $5}' _dc_color_rows "$@"
  _dc_section Networks "$rows" $'NAME\tSTATE' '$1 == "network" {print $2, $3}' _dc_color_rows "$@"
  _dc_has config "$rows" && _dc_section Configs "$rows" $'NAME\tSTATE\tSOURCE\tSERVICES' '$1 == "config" {print $2, $3, $4, $5}' _dc_color_sources "$@"
  _dc_has secret "$rows" && _dc_section Secrets "$rows" $'NAME\tSTATE\tSOURCE\tSERVICES' '$1 == "secret" {print $2, $3, $4, $5}' _dc_color_sources "$@"
  return 0
}

_dc_ps() {
  local FMT="table {{.ID}}\t{{.Name}}\t{{.Service}}\t{{.Image}}\t{{.CreatedAt}}\t{{.State}}\t{{.Status}}"
  if [ $# -eq 0 ]; then
    docker compose ps -a --format "$FMT"
    return
  fi
  _dc_parse "$@" || return 1
  docker compose "${DC_PROFILE_FLAGS[@]}" ps -a --format "$FMT" "${DC_SERVICES[@]}"
}

_dc_help() {
  cat <<'EOF'
Usage: dc <command> [:profile ...] [service-pattern ...]

  Args prefixed with ':' are profile-name patterns (e.g., :dev).
  Other args are service-name patterns. Both are regex, combined with '|'.

Commands:
  ls     [pattern ...]                  List profiles, .env variables, services, volumes, networks, configs and secrets
  ps     [:profile ...] [service ...]   List the project's containers, stopped ones included
  up     [:profile ...] [service ...]   Start services (detached)
  stop   [:profile ...] [service ...]   Stop services
  down   [:profile ...] [service ...]   Take down services and remove their volumes (-v, with confirmation)
  pull   [:profile ...] [service ...]   Pull images
  build  [:profile ...] [service ...]   Build images
  logs   [:profile ...] [service ...]   Show logs
  tail   [:profile ...] [service ...]   Follow (-f) logs

Examples:
  dc ls                       List every service, volume and network
  dc ls web                   Only rows matching 'web' (names, containers, images, states...)
  dc ps                       List all compose containers
  dc ps :dev web              Containers in the 'dev' profile matching 'web'
  dc up                       Start the services without a profile
  dc up :dev :base            Also start those in the 'dev' and 'base' profiles
  dc up web                   Start services matching 'web'
  dc up :dev web db           In 'dev' profile, start services matching 'web' or 'db'
  dc tail web                 Follow logs for services matching 'web'
  dc down :prod
EOF
}

function dc() {
  if [ -z "$1" ] || [ "$1" == "help" ]; then _dc_help; return; fi
  _shorti_require docker || return $?
  local CMD="$1"
  shift
  case "$CMD" in
    ls)    _dc_ls "$@" ;;
    ps)    _dc_ps "$@" ;;
    up)    _dc_up "$@" ;;
    stop)  _dc_stop "$@" ;;
    down)  _dc_down "$@" ;;
    pull)  _dc_pull "$@" ;;
    build) _dc_build "$@" ;;
    logs)  _dc_logs "$@" ;;
    tail)  _dc_tail "$@" ;;
    *)     echo "Unknown command: $CMD" >&2; echo "" >&2; _dc_help >&2; return 1 ;;
  esac
}
