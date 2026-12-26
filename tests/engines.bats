#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  ROOT="$HOME/.local/share/strata"
  # omlx vero del Mac mai visibile: formula finta, spenta
  mkdir -p "$BATS_TEST_TMPDIR/Cellar/omlx/1/bin"
  printf '#!/bin/sh\necho "$*" >>"%s/omlx.calls"\n' "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/Cellar/omlx/1/bin/omlx"
  chmod +x "$BATS_TEST_TMPDIR/Cellar/omlx/1/bin/omlx"
  ln -s "$BATS_TEST_TMPDIR/Cellar/omlx/1/bin/omlx" "$BATS_TEST_TMPDIR/stubs/omlx"
  make_stub brew osascript
}

# strata finto: --status stampa $1, --stop si registra.
fake_strata() {
  mkdir -p "$ROOT/terminal/0.1/bin" "$ROOT/components" "$ROOT/install" "$HOME/.local/bin"
  ln -sfn "$ROOT/terminal/0.1" "$ROOT/terminal/current"
  printf '%s' "$1" >"$BATS_TEST_TMPDIR/strata.json"
  printf '#!/bin/sh\necho "$*" >>"%s/strata.calls"\ncase "$*" in *--status*) cat "%s/strata.json" ;; esac\n' \
    "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" >"$ROOT/terminal/0.1/bin/strata"
  chmod +x "$ROOT/terminal/0.1/bin/strata"
  ln -sfn "$ROOT/terminal/current/bin/strata" "$HOME/.local/bin/strata"
}

# curl finto: $1 = url che risponde, $2 = corpo; ogni altro indirizzo rifiuta la connessione.
fake_curl() {
  printf '#!/bin/sh\nfor u; do :; done\n[ "$u" = "%s" ] || exit 7\ncat <<"E"\n%s\nE\n' "$1" "$2" >"$BATS_TEST_TMPDIR/stubs/curl"
}

add_models() { mkdir -p "$ROOT/Strata-data/models/m" "$ROOT/Strata-data/packs"; echo x >"$ROOT/Strata-data/models/m/a.gguf"; }

engine() { jq -c --arg i "$1" ".engines[] | select(.id == \$i) | $2" <<<"$output"; }

@test "engines-status: niente installato o acceso" {
  run --separate-stderr "$DEVBAR" run engines-status
  [ "$status" -eq 0 ]
  schema_ok engines-status "$output"
  [ "$(engine strata '[.installed,.removable,.state,.models.bytes]')" = '[false,false,"stopped",0]' ]
  [ "$(engine omlx '[.installed,.removable,.state]')" = '[true,true,"stopped"]' ]
}

@test "engines-status: strata in avvio, poi pronto con la dashboard" {
  fake_strata '{"running":[{"state":"starting","url":"http://127.0.0.1:9090"}]}'
  run --separate-stderr "$DEVBAR" run engines-status
  [ "$(engine strata '[.state,.dashboard]')" = '["starting",null]' ]
  fake_strata '{"running":[{"state":"ready","url":"http://127.0.0.1:9090"}]}'
  fake_curl http://127.0.0.1:9090/health '{"service":"strata","model":"qwen"}'
  run --separate-stderr "$DEVBAR" run engines-status
  # /api-monitor non risponde: pagina principale
  [ "$(engine strata '[.state,.detail,.dashboard]')" = '["ready","qwen","http://127.0.0.1:9090/"]' ]
  fake_curl http://127.0.0.1:9090/api-monitor 200
  run --separate-stderr "$DEVBAR" run engines-status
  [ "$(engine strata .dashboard)" = '"http://127.0.0.1:9090/api-monitor"' ]
}

@test "engines-status: omlx pronto e in avvio, porta dalle impostazioni; altro servizio ignorato" {
  mkdir -p "$HOME/.omlx"
  echo '{"server":{"host":"0.0.0.0","port":8123},"model":{"model_dirs":["/Volumes/X/m"]}}' >"$HOME/.omlx/settings.json"
  fake_curl http://127.0.0.1:8123/health "$(cat "$DEVBAR_REPO/tests/fixtures/engines/omlx-health.json")"
  run --separate-stderr "$DEVBAR" run engines-status
  schema_ok engines-status "$output"
  [ "$(engine omlx '[.state,.detail,.dashboard]')" = '["ready","1 modello in memoria","http://127.0.0.1:8123/admin/dashboard"]' ]
  [ "$(engine omlx .models.external)" = '["/Volumes/X/m"]' ]
  fake_curl http://127.0.0.1:8123/health '{"status":"loading","engine_pool":null}'
  run --separate-stderr "$DEVBAR" run engines-status
  [ "$(engine omlx .state)" = '"starting"' ]
  fake_curl http://127.0.0.1:8123/health '{"status":"healthy"}'
  run --separate-stderr "$DEVBAR" run engines-status
  [ "$(engine omlx .state)" = '"stopped"' ]
}

@test "engine-install: piano, terminale, id sconosciuto" {
  run --separate-stderr "$DEVBAR" run engine-install omlx
  [ "$(jq -r '.commands[1]' <<<"$output")" = "brew install --formula jundot/omlx/omlx" ]
  [ ! -e "$BATS_TEST_TMPDIR/brew.calls" ]
  run --separate-stderr "$DEVBAR" run engine-install strata
  [[ "$(jq -r '.commands[0]' <<<"$output")" == "curl -fsSL https://github.com/Niko1221/Strata/"* ]]
  run --separate-stderr "$DEVBAR" run engine-install strata --yes
  [ "$(jq -r .terminal <<<"$output")" = true ]
  grep -q "engine-install strata --yes --here" "$BATS_TEST_TMPDIR/osascript.calls"
  run --separate-stderr "$DEVBAR" run engine-install vllm
  [ "$status" -eq 2 ]
}

@test "engine-install --here: omlx con brew; strata con download fallito dà errore" {
  run --separate-stderr "$DEVBAR" run engine-install omlx --yes --here
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/brew.calls")" = "$(printf 'tap jundot/omlx https://github.com/jundot/omlx\ninstall --formula jundot/omlx/omlx')" ]
  run --separate-stderr "$DEVBAR" run engine-install strata --yes --here
  [ "$status" -eq 2 ]
}

@test "engine-remove strata: toglie il motore, i modelli restano" {
  fake_strata '{"running":[]}'
  add_models
  run --separate-stderr "$DEVBAR" run engine-remove strata
  [ -e "$ROOT/terminal" ]
  run --separate-stderr "$DEVBAR" run engine-remove strata --yes --here
  [ "$status" -eq 0 ]
  grep -q -- "launch --stop" "$BATS_TEST_TMPDIR/strata.calls"
  [ ! -e "$ROOT/terminal" ] && [ ! -e "$ROOT/components" ] && [ ! -L "$HOME/.local/bin/strata" ]
  [ -f "$ROOT/Strata-data/models/m/a.gguf" ] && [ -d "$ROOT/install" ]
}

@test "engine-remove: se il motore non si ferma non cancella nulla" {
  fake_strata '{"running":[{"state":"ready","url":"http://127.0.0.1:9090"}]}'
  run --separate-stderr "$DEVBAR" run engine-remove strata --yes --here
  [ "$status" -eq 2 ]
  [ -e "$ROOT/terminal/current/bin/strata" ]
}

@test "engine-remove omlx: stop e brew uninstall; app non Homebrew rifiutata" {
  run --separate-stderr "$DEVBAR" run engine-remove omlx --yes --here
  [ "$status" -eq 0 ]
  grep -qx "stop" "$BATS_TEST_TMPDIR/omlx.calls"
  grep -qx "uninstall --formula jundot/omlx/omlx" "$BATS_TEST_TMPDIR/brew.calls"
  make_stub omlx
  run --separate-stderr "$DEVBAR" run engine-remove omlx
  [ "$status" -eq 2 ]
}

@test "engine-models-remove: solo i modelli; rifiutato se il motore gira o se la cartella è un link" {
  fake_strata '{"running":[{"state":"ready","url":"http://127.0.0.1:9090"}]}'
  add_models
  run --separate-stderr "$DEVBAR" run engine-models-remove strata --yes --here
  [ "$status" -eq 2 ]
  [ -f "$ROOT/Strata-data/models/m/a.gguf" ]
  fake_strata '{"running":[]}'
  run --separate-stderr "$DEVBAR" run engine-models-remove strata
  [ "$(jq -r '.commands[0]' <<<"$output")" = "rm -rf $ROOT/Strata-data/models" ]
  [ -f "$ROOT/Strata-data/models/m/a.gguf" ]
  run --separate-stderr "$DEVBAR" run engine-models-remove strata --yes --here
  [ "$status" -eq 0 ]
  [ ! -e "$ROOT/Strata-data/models/m" ] && [ -x "$ROOT/terminal/current/bin/strata" ]
  mkdir -p "$HOME/altrove" "$HOME/.omlx"
  echo x >"$HOME/altrove/a"
  ln -s "$HOME/altrove" "$HOME/.omlx/models"
  run --separate-stderr "$DEVBAR" run engine-models-remove omlx --yes --here
  [ "$status" -eq 2 ]
  [ -f "$HOME/altrove/a" ]
}
