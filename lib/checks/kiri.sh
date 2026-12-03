#!/usr/bin/env bash
# devbar: check kiri (motore e container). Informativo: rc 1 se installato.

# kiri_bin: percorso del binario kiri. Il cask lo installa solo in ~/.kiri/bin (fuori dal PATH
# di un LaunchAgent): prima il PATH (gli stub dei test vincono), poi la cartella del cask.
kiri_bin() {
  command -v kiri 2>/dev/null && return 0
  [ -x "$HOME/.kiri/bin/kiri" ] && { echo "$HOME/.kiri/bin/kiri"; return 0; }
  return 1
}

# check_kiri: stato da `kiri engine status --json` (non sveglia la VM, rc 1 se spento);
# container da `docker stats` solo se la VM è sveglia e ne ha: un comando docker la
# sveglierebbe, e il check gira ogni minuto.
check_kiri() {
  local kiri raw rc=0 engine sock running containers stats
  kiri="$(kiri_bin)" || emit unconfigured 0 "kiri non installato"
  raw="$("$kiri" engine status --json 2>/dev/null)" || rc=$?
  if jq -e 'type == "object" and (.state | type) == "string" and (.stopped | type) == "boolean"' <<<"$raw" >/dev/null 2>&1; then
    engine="$(jq -c '{state: (if .stopped then "stopped" else .state end), version: (.version // ""),
      cpus: (.cpus // 0), memoryBytes: (.memory_bytes // 0), containersRunning: (.containers_running // 0)}' <<<"$raw")"
    sock="$(jq -r '.socket // empty' <<<"$raw")"
  elif [ "$rc" -ne 0 ]; then
    # nessun JSON e rc != 0: il demone non risponde, Kiri è spento
    engine='{"state":"stopped","version":"","cpus":0,"memoryBytes":0,"containersRunning":0}'
  else
    format_error kiri "$kiri" --version
  fi
  [ -n "${sock:-}" ] || sock="$HOME/.kiri/run/docker.sock"
  running=0
  [ "$(jq -r .state <<<"$engine")" = stopped ] || running=1
  containers='[]'
  if [ "$(jq -r '.state == "awake" and .containersRunning > 0' <<<"$engine")" = true ]; then
    if command -v docker >/dev/null 2>&1 &&
      stats="$(docker -H "unix://$sock" stats --no-stream --format json 2>/dev/null)"; then
      containers="$(printf '%s\n' "$stats" | jq -c -s '
        map(select(type == "object")
          | {id: (.ID // .Container // ""), name: (.Name // ""), cpu: (.CPUPerc // ""),
             mem: ((.MemUsage // "") | split(" / ")[0])})' 2>/dev/null)" || containers='[]'
      [ -n "$containers" ] || containers='[]'
    else
      echo "devbar: docker non raggiungibile (container kiri non elencati)" >&2
    fi
  fi
  local n summary extra
  n="$(jq 'length' <<<"$containers")"
  case "$(jq -r .state <<<"$engine")" in
    stopped) summary="Kiri spento" ;;
    asleep) summary="Kiri in pausa" ;;
    *) summary="Kiri attivo, $n container" ;;
  esac
  extra="$(jq -nc --argjson e "$engine" --argjson c "$containers" '{engine:$e,containers:$c}')"
  emit ok "$running" "$summary" "[]" "$extra"
}
