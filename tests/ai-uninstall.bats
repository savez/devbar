#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  make_stub rtk tokensave claude
  DEVBAR="$DEVBAR_REPO/bin/devbar"
}

@test "ai-uninstall: tool o harness non validi, rc 2" {
  run --separate-stderr "$DEVBAR" run ai-uninstall nope claude
  [ "$status" -eq 2 ]
  [ "$(jq -r .status <<<"$output")" = error ]
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk '../x'
  [ "$status" -eq 2 ]
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk
  [ "$status" -eq 2 ]
  [ ! -e "$BATS_TEST_TMPDIR/rtk.calls" ]
}

@test "ai-uninstall: harness non supportato dallo strumento, rc 2" {
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk gemini --yes
  [ "$status" -eq 2 ]
  [ ! -e "$BATS_TEST_TMPDIR/rtk.calls" ]
}

@test "ai-uninstall caveman: non disponibile, rc 2" {
  run --separate-stderr "$DEVBAR" run ai-uninstall caveman claude
  [ "$status" -eq 2 ]
  [[ "$(jq -r .error <<<"$output")" == *"disinstallazione non disponibile"* ]]
}

@test "ai-uninstall rtk senza --yes: piano per harness, non esegue" {
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk claude opencode cursor copilot
  [ "$status" -eq 0 ]
  [ "$(jq -r .plan <<<"$output")" = true ]
  [[ "$output" == *"rtk init -g --uninstall"* ]]
  [[ "$output" == *"rtk init -g --opencode --uninstall"* ]]
  [[ "$output" == *"rtk init -g --agent cursor --uninstall"* ]]
  [[ "$output" == *"copilot-instructions.md"* && "$output" == *"rtk-run"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/rtk.calls" ]
}

@test "ai-uninstall rtk claude --yes: esegue init --uninstall, config invariata" {
  write_config '{"harnesses":["claude","codex"]}'
  export STUB_RTK_FIXTURE=show-all.txt
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk claude --yes
  [ "$status" -eq 0 ]
  grep -q "init -g --uninstall" "$BATS_TEST_TMPDIR/rtk.calls"
  [ "$(jq -c .harnesses "$DEVBAR_CONFIG")" = '["claude","codex"]' ]
  [ "$(jq -r .tool <<<"$output")" = rtk ]
}

@test "ai-uninstall rtk fallito: rc 2" {
  export STUB_RTK_INIT_RC=1
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk claude --yes
  [ "$status" -eq 2 ]
  [ "$(jq -r .status <<<"$output")" = error ]
}

@test "ai-uninstall rtk copilot --yes: toglie blocco e rtk-run, il resto resta" {
  mkdir -p "$HOME/.copilot" "$HOME/.local/bin"
  printf 'mie regole\n\n<!-- BEGIN RTK MANAGED BLOCK -->\nUse rtk-run\n<!-- END RTK MANAGED BLOCK -->\n' >"$HOME/.copilot/copilot-instructions.md"
  : >"$HOME/.local/bin/rtk-run"
  export STUB_RTK_FIXTURE=show-all.txt
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk copilot --yes
  [ "$status" -eq 0 ]
  ! grep -q 'RTK MANAGED' "$HOME/.copilot/copilot-instructions.md"
  grep -q 'mie regole' "$HOME/.copilot/copilot-instructions.md"
  [ ! -e "$HOME/.local/bin/rtk-run" ]
  [ ! -e "$BATS_TEST_TMPDIR/rtk.calls" ] || ! grep -q uninstall "$BATS_TEST_TMPDIR/rtk.calls"
}

@test "ai-uninstall tokensave: piano con --agent e --keep-git-hooks, mai senza --agent" {
  run --separate-stderr "$DEVBAR" run ai-uninstall tokensave claude opencode
  [ "$status" -eq 0 ]
  [[ "$output" == *"tokensave uninstall --agent claude --keep-git-hooks"* ]]
  [[ "$output" == *"tokensave uninstall --agent opencode --keep-git-hooks"* ]]
  [[ "$output" == *"~/.claude.json"* ]]
  [[ "$output" != *"tokensave uninstall --keep"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/tokensave.calls" ]
}

@test "ai-uninstall tokensave claude --yes: chiama uninstall e toglie il blocco di devbar" {
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  mkdir -p "$CLAUDE_CONFIG_DIR"
  printf '@RTK.md\n\n<!-- devbar:tokensave:begin -->\nregole\n<!-- devbar:tokensave:end -->\n' >"$CLAUDE_CONFIG_DIR/CLAUDE.md"
  run --separate-stderr "$DEVBAR" run ai-uninstall tokensave claude --yes
  [ "$status" -eq 0 ]
  grep -qx "uninstall --agent claude --keep-git-hooks" "$BATS_TEST_TMPDIR/tokensave.calls"
  ! grep -q 'devbar:tokensave' "$CLAUDE_CONFIG_DIR/CLAUDE.md"
  grep -q '@RTK.md' "$CLAUDE_CONFIG_DIR/CLAUDE.md"
}

@test "ai-uninstall tokensave fallito: rc 2, il blocco resta" {
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  mkdir -p "$CLAUDE_CONFIG_DIR"
  printf '<!-- devbar:tokensave:begin -->\nregole\n<!-- devbar:tokensave:end -->\n' >"$CLAUDE_CONFIG_DIR/CLAUDE.md"
  export STUB_TOKENSAVE_UNINSTALL_RC=1
  run --separate-stderr "$DEVBAR" run ai-uninstall tokensave claude --yes
  [ "$status" -eq 2 ]
  grep -q 'devbar:tokensave' "$CLAUDE_CONFIG_DIR/CLAUDE.md"
}

@test "ai-uninstall rtk claude/opencode: il piano dice che rtk toglie RTK da tutti gli harness" {
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk claude
  [[ "$output" == *"anche da OpenCode e Cursor"* ]]
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk opencode
  [[ "$output" == *"anche da OpenCode e Cursor"* ]]
  run --separate-stderr "$DEVBAR" run ai-uninstall rtk cursor
  [[ "$output" != *"anche da OpenCode e Cursor"* ]]
}

@test "rtk: l'uninstall di claude registra nel journal i file di tutti gli harness che rtk tocca" {
  run in_common "source '$DEVBAR_REPO/lib/ai/rtk.sh'; _rtk_uninstall_paths claude"
  [[ "$output" == *"/.cursor/hooks.json"* && "$output" == *"/plugins/rtk.ts"* && "$output" == *"/RTK.md"* ]]
  run in_common "source '$DEVBAR_REPO/lib/ai/rtk.sh'; _rtk_uninstall_paths cursor"
  [[ "$output" != *"RTK.md"* ]]
}
