#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  S="$CLAUDE_CONFIG_DIR/settings.json"
  mkdir -p "$CLAUDE_CONFIG_DIR"
}

@test "code-mode status: spento senza settings.json, claude non trovato" {
  run --separate-stderr "$DEVBAR" run code-mode status
  [ "$status" -eq 0 ]
  [ "$(jq -r .enabled <<<"$output")" = false ]
  [ "$(jq -r .settingsValid <<<"$output")" = true ]
}

@test "code-mode status: acceso quando env vale \"1\", claude trovato" {
  make_stub claude
  jq -n '{env:{CLAUDE_CODE_EXPERIMENTAL_CODE_MODE:"1"}}' >"$S"
  run --separate-stderr "$DEVBAR" run code-mode status
  [ "$(jq -r .enabled <<<"$output")" = true ]
  [ "$(jq -r .claudeFound <<<"$output")" = true ]
}

@test "code-mode on senza --yes: piano, nessuna scrittura" {
  run --separate-stderr "$DEVBAR" run code-mode on
  [ "$status" -eq 0 ]
  [ "$(jq -r .plan <<<"$output")" = true ]
  [[ "$output" == *"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE"* ]]
  [ ! -e "$S" ]
}

@test "code-mode on --yes: scrive env, altre chiavi preservate; off la toglie" {
  jq -n '{model:"x",env:{A:"1"}}' >"$S"
  run --separate-stderr "$DEVBAR" run code-mode on --yes
  [ "$status" -eq 0 ]
  [ "$(jq -r .env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE "$S")" = 1 ]
  [ "$(jq -r .env.A "$S")" = 1 ] && [ "$(jq -r .model "$S")" = x ]
  run --separate-stderr "$DEVBAR" run code-mode off --yes
  [ "$(jq -c .env "$S")" = '{"A":"1"}' ]
}

@test "code-mode off: se env resta vuoto la chiave env sparisce" {
  jq -n '{env:{CLAUDE_CODE_EXPERIMENTAL_CODE_MODE:"1"}}' >"$S"
  "$DEVBAR" run code-mode off --yes >/dev/null 2>&1
  [ "$(jq -c 'has("env")' "$S")" = false ]
}

@test "code-mode: settings.json non valido, rc 2 e file intatto" {
  printf 'non json' >"$S"
  run --separate-stderr "$DEVBAR" run code-mode on --yes
  [ "$status" -eq 2 ]
  [ "$(cat "$S")" = 'non json' ]
  run --separate-stderr "$DEVBAR" run code-mode status
  [ "$(jq -r .settingsValid <<<"$output")" = false ]
}

@test "code-mode: argomento non valido, rc 2" {
  run --separate-stderr "$DEVBAR" run code-mode boh
  [ "$status" -eq 2 ]
}
