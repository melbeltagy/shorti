# oh-my-posh: the prompt theme next to this file, for interactive shells with oh-my-posh installed.

_omp_init() {
  [[ $- == *i* ]] || return 0
  command -v oh-my-posh >/dev/null || return 0
  eval "$(oh-my-posh init bash --config "$(dirname "${BASH_SOURCE[0]}")/shorti.omp.json")"
}

_omp_init
