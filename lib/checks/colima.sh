#!/usr/bin/env bash
# devbar: check colima (profili e container). Informativo: rc 1 se installato.

# colima_socket <profilo>: socket docker del profilo (cartella dati di colima: COLIMA_HOME, ~/.colima o XDG).
colima_socket() {
  local base="${COLIMA_HOME:-$HOME/.colima}"
  if [ -z "${COLIMA_HOME:-}" ] && [ ! -d "$base" ] && [ -n "${XDG_CONFIG_HOME:-}" ]; then base="$XDG_CONFIG_HOME/colima"; fi
  echo "$base/$1/docker.sock"
}

# check_colima: profili da `colima list --json` (una riga JSON per profilo);
# container da docker, per ogni profilo Running.
check_colima() {
  require_tool colima
  local raw profiles running containers name list
  raw="$(colima list --json 2>/dev/null || true)"
  # nessun output = nessun profilo; altrimenti ogni riga deve essere un profilo con name e status
  profiles='[]'
  if [ -n "$raw" ]; then
    profiles="$(printf '%s\n' "$raw" | jq -c -s '
      if all(.[]; type == "object" and (.name | type) == "string" and (.status | type) == "string")
      then map({name, status, cpus: (.cpus // 0), memoryBytes: (.memory // 0), diskBytes: (.disk // 0)})
      else empty end' 2>/dev/null)" || profiles=""
    [ -n "$profiles" ] || format_error colima colima version
  fi
  running="$(jq '[.[] | select(.status == "Running")] | length' <<<"$profiles")"
  containers='[]'
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    if list="$(docker_containers "$(colima_socket "$name")")"; then
      containers="$(jq -c --arg p "$name" --argjson l "$list" '. + ($l | map(. + {profile: $p}))' <<<"$containers")"
    else
      echo "devbar: docker non raggiungibile (container del profilo $name non elencati)" >&2
    fi
  done <<<"$(jq -r '.[] | select(.status == "Running") | .name' <<<"$profiles")"
  local n summary extra
  n="$(jq '[.[] | select(.state == "running")] | length' <<<"$containers")"
  if [ "$running" -gt 0 ]; then
    summary="$running profili colima attivi, $n container"
    [ "$running" -eq 1 ] && summary="1 profilo colima attivo, $n container"
  else
    summary="Colima spento"
  fi
  extra="$(jq -nc --argjson p "$profiles" --argjson c "$containers" '{profiles:$p,containers:$c}')"
  emit ok "$running" "$summary" "[]" "$extra"
}
