#!/usr/bin/env bash
# devbar: elenco dei container di un motore docker, comune a colima e kiri.

# docker_containers <socket>: array JSON dei container (anche spenti) con i consumi di quelli
# accesi. Sempre `-H`: il contesto docker attivo può essere di un altro motore. rc 1 se docker non risponde.
docker_containers() {
  local host="unix://$1" ps stats=''
  command -v docker >/dev/null 2>&1 || return 1
  ps="$(docker -H "$host" ps -a --format json 2>/dev/null)" || return 1
  if jq -e -s 'any(.[]; .State == "running")' <<<"$ps" >/dev/null 2>&1; then
    stats="$(docker -H "$host" stats --no-stream --format json 2>/dev/null)" || stats=''
  fi
  jq -c -s --arg stats "$stats" '
    def bytes: (capture("^(?<n>[0-9.]+)(?<u>[A-Za-z]+)$") // null)
      | if . == null then 0 else (.n | tonumber) * ({B:1, KiB:1024, MiB:1048576, GiB:1073741824, TiB:1099511627776,
          kB:1000, MB:1000000, GB:1000000000, TB:1000000000000}[.u] // 0) | floor end;
    def compose($k): [(.Labels // "") | match("(?:^|,)" + ($k | gsub("\\."; "\\.")) + "=([^,]*)").captures[0].string][0] // "";
    ([$stats | split("\n")[] | fromjson? | select(type == "object")
      | {key: (.ID // .Container // "")[0:12], value: .}] | from_entries) as $use
    | map(select(type == "object") | (.ID // "")[0:12] as $id | ($use[$id] // {}) as $s
      | {id: $id, name: (.Names // ""), state: (.State // ""),
         health: ([(.Status // "") | match("\\((?:health: )?(healthy|unhealthy|starting)\\)").captures[0].string][0] // ""),
         project: compose("com.docker.compose.project"), service: compose("com.docker.compose.service"),
         image: (.Image // ""),
         ports: ([(.Ports // "") | match(":([0-9]+)(?:-[0-9]+)?->([0-9]+)(?:-[0-9]+)?/tcp"; "g").captures
                  | {host: (.[0].string | tonumber), container: (.[1].string | tonumber)}] | unique),
         cpuPercent: (($s.CPUPerc // "") | rtrimstr("%") | tonumber? // 0),
         memoryBytes: (($s.MemUsage // "") | split(" / ")[0] // "" | bytes)})' <<<"$ps" 2>/dev/null
}
