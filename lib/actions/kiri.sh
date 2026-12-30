#!/usr/bin/env bash
# devbar: azioni kiri.

# _kiri <args...>: lancia kiri (anche fuori dal PATH); rc 2 se manca.
_kiri() {
  local bin
  bin="$(kiri_bin)" || { echo "devbar: kiri non installato" >&2; return 2; }
  "$bin" "$@"
}

# action_kiri_start / action_kiri_stop: avvia o ferma il motore.
action_kiri_start() { _kiri engine start; }
action_kiri_stop() { _kiri engine stop; }

# action_kiri_container_stop <id>: `kiri stop` punta sempre a Kiri, qualunque sia il contesto docker.
action_kiri_container_stop() {
  _colima_valid_id "${1:-}" || { echo "uso: devbar run kiri-container-stop <id>" >&2; return 2; }
  _kiri stop "$1"
}

# action_kiri_container_start <id>
action_kiri_container_start() {
  _colima_valid_id "${1:-}" || { echo "uso: devbar run kiri-container-start <id>" >&2; return 2; }
  _kiri container start "$1"
}

# action_kiri_logs <id>: `kiri logs -f <id>` nel terminale.
action_kiri_logs() {
  local bin
  _colima_valid_id "${1:-}" || { echo "uso: devbar run kiri-logs <id>" >&2; return 2; }
  bin="$(kiri_bin)" || { echo "devbar: kiri non installato" >&2; return 2; }
  open_in_terminal "$bin" logs -f "$1"
}

# action_kiri_open: apre l'app desktop (Kiri.app).
action_kiri_open() { open -a Kiri; }
