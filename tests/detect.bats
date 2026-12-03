#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  export DEVBAR_APPLICATIONS_DIR="$BATS_TEST_TMPDIR/apps"
  mkdir -p "$DEVBAR_APPLICATIONS_DIR"
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  # PATH isolato: niente harness/tool reali della macchina (solo jq + base di sistema)
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -sf "$(command -v jq)" "$BATS_TEST_TMPDIR/bin/jq"
  export PATH="$BATS_TEST_TMPDIR/stubs:$DEVBAR_REPO/tests/stubs:$BATS_TEST_TMPDIR/bin:/usr/bin:/bin"
}

@test "detect: harness da cartella e da binario, managed da config" {
  mkdir -p "$HOME/.codex"
  make_stub claude
  write_config '{"harnesses":["claude"]}'
  run --separate-stderr "$DEVBAR" detect
  [ "$status" -eq 0 ]
  [ "$(jq -r '.harnesses[]|select(.id=="codex")|.installed' <<<"$output")" = true ]
  [ "$(jq -r '.harnesses[]|select(.id=="codex")|.managed' <<<"$output")" = false ]
  [ "$(jq -r '.harnesses[]|select(.id=="claude")|.installed' <<<"$output")" = true ]
  [ "$(jq -r '.harnesses[]|select(.id=="claude")|.managed' <<<"$output")" = true ]
  [ "$(jq -r '.harnesses[]|select(.id=="gemini")|.installed' <<<"$output")" = false ]
  [ "$(jq -r '.harnesses|length' <<<"$output")" = 6 ]
}

@test "detect: tools e cork" {
  make_stub rtk brew
  mkdir -p "$DEVBAR_APPLICATIONS_DIR/Cork.app"
  run --separate-stderr "$DEVBAR" detect
  [ "$(jq -r '.tools.rtk' <<<"$output")" = true ]
  [ "$(jq -r '.tools.brew' <<<"$output")" = true ]
  [ "$(jq -r '.tools.cork' <<<"$output")" = true ]
  [ "$(jq -r '.tools|keys|length' <<<"$output")" = 9 ]
}

@test "check harnesses: codex installato non managed -> rc 0 items [codex]" {
  mkdir -p "$HOME/.codex"
  make_stub claude
  write_config '{"harnesses":["claude"]}'
  run --separate-stderr "$DEVBAR" check harnesses
  [ "$status" -eq 0 ]
  [ "$(jq -c .items <<<"$output")" = '["codex"]' ]
}

@test "check harnesses: tutto managed -> rc 1" {
  mkdir -p "$HOME/.codex"
  write_config '{"harnesses":["codex"]}'
  run --separate-stderr "$DEVBAR" check harnesses
  [ "$status" -eq 1 ]
  [ "$(jq -c .items <<<"$output")" = '[]' ]
}

@test "check harnesses: config vuota -> rc 0 elenca gli installati" {
  mkdir -p "$HOME/.codex" "$HOME/.gemini"
  run --separate-stderr "$DEVBAR" check harnesses
  [ "$status" -eq 0 ]
  [ "$(jq -c '.items|sort' <<<"$output")" = '["codex","gemini"]' ]
}

@test "check all: brew fallisce, gli altri presenti" {
  make_stub brew
  export STUB_BREW_RC=1
  run --separate-stderr "$DEVBAR" check all
  [ "$status" -eq 1 ]
  [ "$(jq -r '.["brew-outdated"].rc' <<<"$output")" = 2 ]
  for k in brew-vulns npm-audit composer-audit colima kiri rtk tokensave caveman claude-usage harnesses; do
    [ "$(jq -r --arg k "$k" 'has($k)' <<<"$output")" = true ]
    [ "$(jq -r --arg k "$k" '.[$k]|has("rc")' <<<"$output")" = true ]
  done
  [ "$(jq -r '.harnesses.status' <<<"$output")" = ok ]
}

@test "check all: lock occupato -> busy" {
  mkdir -p "$DEVBAR_CACHE_DIR/devbar.lock.d"
  sleep 30 &
  local p=$!
  echo "$p" >"$DEVBAR_CACHE_DIR/devbar.lock.d/pid"
  run --separate-stderr "$DEVBAR" check all
  kill "$p" 2>/dev/null || true
  [ "$status" -eq 2 ]
  [ "$(jq -r .error <<<"$output")" = busy ]
}

@test "check all: rilascia il lock" {
  run --separate-stderr "$DEVBAR" check all
  [ ! -e "$DEVBAR_CACHE_DIR/devbar.lock.d" ]
}

@test "check all: check oltre DEVBAR_CHECK_TIMEOUT -> riga timeout, altre presenti, lock rilasciato" {
  # rtk finto che non termina; registra il pid del suo figlio per verificare che muoia.
  cat >"$BATS_TEST_TMPDIR/stubs/rtk" <<STUB
#!/usr/bin/env bash
sleep 30 &
echo \$! >"$BATS_TEST_TMPDIR/rtk-child.pid"
wait
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/rtk"
  export DEVBAR_CHECK_TIMEOUT=1
  local start=$SECONDS
  run --separate-stderr "$DEVBAR" check all
  [ "$status" -eq 1 ]
  [ $((SECONDS - start)) -lt 10 ]
  [ "$(jq -c '.rtk' <<<"$output")" = '{"rc":2,"status":"error","summary":"timeout"}' ]
  for k in brew-outdated brew-vulns npm-audit composer-audit colima kiri tokensave caveman claude-usage harnesses; do
    [ "$(jq -r --arg k "$k" '.[$k]|has("rc")' <<<"$output")" = true ]
    [ "$(jq -r --arg k "$k" '.[$k].summary' <<<"$output")" != timeout ]
  done
  [ ! -e "$DEVBAR_CACHE_DIR/devbar.lock.d" ]
  local child
  child="$(cat "$BATS_TEST_TMPDIR/rtk-child.pid")"
  [ -n "$child" ]
  run kill -0 "$child"
  [ "$status" -ne 0 ]
}

@test "check all: DEVBAR_CHECK_TIMEOUT non valido -> default, nessun timeout" {
  export DEVBAR_CHECK_TIMEOUT=abc
  run --separate-stderr "$DEVBAR" check all
  [ "$status" -eq 1 ]
  [ "$(jq '[.[] | select(.summary == "timeout")] | length' <<<"$output")" = 0 ]
}

@test "detect: aiTools = almeno un harness installato supportato dal tool" {
  mkdir -p "$HOME/.codex"
  run --separate-stderr "$DEVBAR" detect
  # codex: lo supportano solo tokensave e TokenEconomizer
  [ "$(jq -c '.aiTools' <<<"$output")" = '{"rtk":false,"caveman":false,"tokensave":true,"tokeneconomizer":true,"statusline":false}' ]
  mkdir -p "$HOME/.copilot"
  run --separate-stderr "$DEVBAR" detect
  [ "$(jq -c '.aiTools' <<<"$output")" = '{"rtk":true,"caveman":true,"tokensave":true,"tokeneconomizer":true,"statusline":false}' ]
  make_stub claude
  run --separate-stderr "$DEVBAR" detect
  [ "$(jq -r '.aiTools.statusline' <<<"$output")" = true ]
}

@test "detect: nessun harness -> aiTools tutti false" {
  run --separate-stderr "$DEVBAR" detect
  [ "$(jq -r '[.aiTools[]]|any' <<<"$output")" = false ]
}
