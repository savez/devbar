#!/usr/bin/env bash
# devbar: azioni colima/docker.

# _colima_valid_id <valore>: solo [A-Za-z0-9_.-], non vuoto, non inizia con '-'.
_colima_valid_id() {
  case "${1:-}" in
    '' | -* | *[!A-Za-z0-9_.-]*) return 1 ;;
  esac
}

# action_colima_start [profilo]
action_colima_start() {
  if [ $# -gt 0 ]; then
    _colima_valid_id "$1" || { echo "devbar: profilo non valido: $1" >&2; return 2; }
    colima start "$1"
  else
    colima start
  fi
}

# action_colima_stop [profilo]
action_colima_stop() {
  if [ $# -gt 0 ]; then
    _colima_valid_id "$1" || { echo "devbar: profilo non valido: $1" >&2; return 2; }
    colima stop "$1"
  else
    colima stop
  fi
}

# _colima_docker_args <verbo> <id> [profilo]: controlla gli argomenti; profilo assente = default.
_colima_docker_args() {
  if _colima_valid_id "${2:-}" && _colima_valid_id "${3:-default}"; then return 0; fi
  echo "uso: devbar run $1 <id> [profilo]" >&2
  return 2
}

# action_container_stop / action_container_start <id> [profilo]: sul docker di colima, qualunque sia il contesto attivo.
action_container_stop() {
  _colima_docker_args container-stop "$@" || return 2
  docker -H "unix://$(colima_socket "${2:-default}")" stop "$1"
}
action_container_start() {
  _colima_docker_args container-start "$@" || return 2
  docker -H "unix://$(colima_socket "${2:-default}")" start "$1"
}

# action_colima_install [--yes]: senza --yes stampa solo il piano; con --yes nel terminale.
action_colima_install() {
  if [ "${1:-}" != "--yes" ]; then
    echo "piano: brew install colima docker (rilancia con --yes per eseguire)"
    return 0
  fi
  open_in_terminal brew install colima docker
}

# action_colima_logs <id> [profilo]: `docker logs -f <id>` nel terminale.
action_colima_logs() {
  _colima_docker_args colima-logs "$@" || return 2
  open_in_terminal docker -H "unix://$(colima_socket "${2:-default}")" logs -f "$1"
}
