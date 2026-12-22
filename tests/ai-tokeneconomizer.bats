#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  make_stub claude codex copilot git
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
}

state_of() { jq -r --arg i "$1" '.harnesses[]|select(.id==$i).state' <<<"$output"; }

@test "ai-status: harness non supportati" {
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$status" -eq 0 ]
  for h in opencode cursor gemini; do [ "$(state_of $h)" = unsupported ]; done
}

@test "ai-status: claude installed solo se il plugin è abilitato" {
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-te-enabled.json
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$(jq -r .installed <<<"$output")" = true ]
  [ "$(state_of claude)" = installed ]
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-te-disabled.json
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$(state_of claude)" = missing ]
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-none.json
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$(jq -r .installed <<<"$output")" = false ]
  [ "$(state_of claude)" = missing ]
}

@test "ai-status: copilot e codex dal testo di plugin list" {
  export STUB_COPILOT_PLUGIN_FIXTURE=plugins-te.txt STUB_CODEX_PLUGIN_FIXTURE=plugins-te.txt
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$(state_of copilot)" = installed ]
  [ "$(state_of codex)" = installed ]
  export STUB_COPILOT_PLUGIN_FIXTURE=plugins-none.txt
  run --separate-stderr "$DEVBAR" run ai-status tokeneconomizer
  [ "$(state_of copilot)" = missing ]
}

@test "ai-status: CLI dell'harness mancante -> missing, rc 0" {
  rm -f "$BATS_TEST_TMPDIR/stubs/codex"
  run --separate-stderr env PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin" "$(command -v bash)" "$DEVBAR" run ai-status tokeneconomizer
  [ "$status" -eq 0 ]
  [ "$(state_of codex)" = missing ]
}

@test "ai-install: TokenEconomizer non si installa più, nessuna chiamata né config" {
  run --separate-stderr "$DEVBAR" run ai-install tokeneconomizer claude --yes
  [ "$status" -eq 2 ]
  [[ "$(jq -r .error <<<"$output")" == *"non disponibile"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/claude.calls" ]
  [ ! -e "$DEVBAR_CONFIG" ]
  run --separate-stderr "$DEVBAR" run ai-install tokeneconomizer claude
  [ "$status" -eq 2 ]
}

@test "tool-install: TokenEconomizer non disponibile, nessun clone" {
  run --separate-stderr "$DEVBAR" run tool-install tokeneconomizer --yes --here
  [ "$status" -eq 2 ]
  [ ! -e "$BATS_TEST_TMPDIR/git.calls" ]
}
