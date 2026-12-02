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
