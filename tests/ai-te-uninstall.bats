#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  make_stub claude codex copilot git
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  export DEVBAR_TE_DIR="$BATS_TEST_TMPDIR/clone"
  mkdir -p "$DEVBAR_TE_DIR/plugin/scripts"
  printf '#!/bin/sh\n' >"$DEVBAR_TE_DIR/plugin/scripts/te"
  chmod +x "$DEVBAR_TE_DIR/plugin/scripts/te"
}

@test "ai-uninstall tokeneconomizer senza --yes: piano e avviso, non esegue" {
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer claude codex
  [ "$status" -eq 0 ]
  [[ "$output" == *"claude plugin uninstall tokeneconomizer@tokeneconomizer"* ]]
  [[ "$output" == *"codex plugin remove tokeneconomizer@tokeneconomizer"* ]]
  [[ "$output" == *"non si può annullare da devbar"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/claude.calls" ]
}

@test "ai-uninstall tokeneconomizer: harness non supportato, rc 2" {
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer opencode --yes
  [ "$status" -eq 2 ]
}

@test "ai-uninstall tokeneconomizer claude --yes: chiama plugin uninstall" {
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer claude --yes
  [ "$status" -eq 0 ]
  grep -qx "plugin uninstall tokeneconomizer@tokeneconomizer" "$BATS_TEST_TMPDIR/claude.calls"
}

@test "ai-uninstall tokeneconomizer: la CLI fallisce, rc 2" {
  export STUB_CLAUDE_PLUGIN_RC=1
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer claude --yes
  [ "$status" -eq 2 ]
  [ "$(jq -r .status <<<"$output")" = error ]
}

@test "ai-uninstall tokeneconomizer: il piano ricorda toolprune restore nei repo" {
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer claude
  [[ "$output" == *"/tokeneconomizer:toolprune restore"* ]]
}

@test "ai-uninstall tokeneconomizer codex --yes: usa plugin remove" {
  make_stub codex
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer codex --yes
  [ "$status" -eq 0 ]
  grep -qx "plugin remove tokeneconomizer@tokeneconomizer" "$BATS_TEST_TMPDIR/codex.calls"
}

@test "ai-uninstall tokeneconomizer senza clone: si disinstalla lo stesso" {
  rm -rf "$DEVBAR_TE_DIR"
  run --separate-stderr "$DEVBAR" run ai-uninstall tokeneconomizer claude --yes
  [ "$status" -eq 0 ]
  grep -qx "plugin uninstall tokeneconomizer@tokeneconomizer" "$BATS_TEST_TMPDIR/claude.calls"
}
