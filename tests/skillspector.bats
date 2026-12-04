#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  # PATH ristretto: solo gli stub del test, jq e i comandi di base (niente brew/uv/skillspector reali).
  # jq via symlink: la sua cartella (es. /opt/homebrew/bin) contiene anche brew.
  ln -sf "$(command -v jq)" "$BATS_TEST_TMPDIR/stubs/jq"
  NOTOOLS_PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin"
}

@test "status: nessun tool" {
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-status
  [ "$status" -eq 0 ]
  [ "$output" = '{"installed":false,"uv":false,"brew":false}' ]
}

@test "status: skillspector in PATH e uv" {
  make_stub skillspector uv
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-status
  [ "$status" -eq 0 ]
  [ "$(jq -r .installed <<<"$output")" = true ]
  [ "$(jq -r .uv <<<"$output")" = true ]
  [ "$(jq -r .brew <<<"$output")" = false ]
}

@test "status: solo in ~/.local/bin" {
  mkdir -p "$HOME/.local/bin"
  ln -s "$DEVBAR_REPO/tests/stubs/_stub" "$HOME/.local/bin/skillspector"
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-status
  [ "$status" -eq 0 ]
  [ "$(jq -r .installed <<<"$output")" = true ]
  run env PATH="$NOTOOLS_PATH" "$(command -v bash)" -c "source '$DEVBAR_REPO/lib/actions/skillspector.sh'; skillspector_bin"
  [ "$output" = "$HOME/.local/bin/skillspector" ]
}
