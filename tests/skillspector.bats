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

URL="git+https://github.com/NVIDIA/skillspector.git"

@test "install: piano con uv presente" {
  make_stub uv
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install
  [ "$status" -eq 0 ]
  [ "$(jq -r .plan <<<"$output")" = true ]
  [ "$(jq '.commands|length' <<<"$output")" -eq 1 ]
  [[ "$(jq -r '.commands[0]' <<<"$output")" == *"--python 3.13"* ]]
  [[ "$(jq -r '.commands[0]' <<<"$output")" == *"$URL"* ]]
}

@test "install: piano senza uv ma con brew" {
  make_stub brew
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install
  [ "$status" -eq 0 ]
  [ "$(jq '.commands|length' <<<"$output")" -eq 2 ]
  [ "$(jq -r '.commands[0]' <<<"$output")" = "brew install uv" ]
}

@test "install: né uv né brew" {
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install
  [ "$status" -eq 2 ]
  [ -n "$(jq -r .error <<<"$output")" ]
}

@test "install --yes: apre il terminale" {
  make_stub uv osascript
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install --yes
  [ "$status" -eq 0 ]
  [ "$(jq -r .terminal <<<"$output")" = true ]
  grep -q "skillspector-install --yes --here" "$BATS_TEST_TMPDIR/osascript.calls"
}

@test "install --yes --here: esegue uv tool install" {
  make_stub uv
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install --yes --here
  [ "$status" -eq 0 ]
  [ "$(jq -r .tool <<<"$output")" = skillspector ]
  grep -q "tool install --python 3.13 $URL" "$BATS_TEST_TMPDIR/uv.calls"
}

@test "install --yes --here: uv fallisce" {
  make_stub uv
  run --separate-stderr env PATH="$NOTOOLS_PATH" STUB_UV_RC=1 "$(command -v bash)" "$DEVBAR" run skillspector-install --yes --here
  [ "$status" -eq 2 ]
  [ -n "$(jq -r .error <<<"$output")" ]
}
