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

# --- scan ---
# scan_env: stub dedicato di skillspector nel PATH ristretto, report in $HOME/Library/...
scan_run() { # scan_run <input> <formato>
  ln -sf "$DEVBAR_REPO/tests/stubs/skillspector" "$BATS_TEST_TMPDIR/stubs/skillspector"
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-scan "$1" "$2"
}

@test "scan: cartella, formato markdown" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  scan_run "$BATS_TEST_TMPDIR/skill" markdown
  [ "$status" -eq 0 ]
  [ "$(jq -r .score <<<"$output")" = 42 ]
  [ "$(jq -r .severity <<<"$output")" = medium ]
  [ "$(jq -r .recommendation <<<"$output")" = review ]
  [ "$(jq -r .findings <<<"$output")" = 2 ]
  [ "$(jq -r .exit <<<"$output")" = 0 ]
  [ "$(jq -r .format <<<"$output")" = markdown ]
  rep="$(jq -r .report <<<"$output")"
  [[ "$rep" == "$HOME/Library/Application Support/devbar/skillspector/skill-"*.md ]]
  [ -f "$rep" ]
  grep -q -- "--no-llm" "$BATS_TEST_TMPDIR/skillspector.calls"
  grep -q -- "--report markdown=" "$BATS_TEST_TMPDIR/skillspector.calls"
}

@test "scan: formato json" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  scan_run "$BATS_TEST_TMPDIR/skill" json
  [ "$status" -eq 0 ]
  rep="$(jq -r .report <<<"$output")"
  [[ "$rep" == *.json ]]
  [ -f "$rep" ]
  [ "$(jq -r .risk_assessment.score "$rep")" = 42 ]
  ! grep -q -- "--report" "$BATS_TEST_TMPDIR/skillspector.calls"
}

@test "scan: exit 1 è valido" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  STUB_SKILLSPECTOR_RC=1 scan_run "$BATS_TEST_TMPDIR/skill" sarif
  [ "$status" -eq 0 ]
  [ "$(jq -r .exit <<<"$output")" = 1 ]
  [ "$(jq -r .score <<<"$output")" = 42 ]
  [[ "$(jq -r .report <<<"$output")" == *.sarif ]]
  [ -f "$(jq -r .report <<<"$output")" ]
}

@test "scan: exit 2" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  STUB_SKILLSPECTOR_RC=2 scan_run "$BATS_TEST_TMPDIR/skill" json
  [ "$status" -eq 2 ]
  [ -n "$(jq -r .error <<<"$output")" ]
}

@test "scan: JSON illeggibile con exit 0" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  STUB_SKILLSPECTOR_BADJSON=1 scan_run "$BATS_TEST_TMPDIR/skill" markdown
  [ "$status" -eq 0 ]
  [ "$(jq -r .score <<<"$output")" = null ]
  [ "$(jq -r .findings <<<"$output")" = null ]
  [ "$(jq -r .severity <<<"$output")" = null ]
  [ -f "$(jq -r .report <<<"$output")" ]
}

@test "scan: input --help rifiutato" {
  scan_run --help json
  [ "$status" -eq 2 ]
  [ -n "$(jq -r .error <<<"$output")" ]
  [ ! -e "$BATS_TEST_TMPDIR/skillspector.calls" ]
}

@test "scan: percorso con spazi e apostrofo" {
  d="$BATS_TEST_TMPDIR/la mia skill's"
  mkdir -p "$d"
  scan_run "$d" markdown
  [ "$status" -eq 0 ]
  grep -qF -- "scan $(cd "$d" && pwd -P) --no-llm" "$BATS_TEST_TMPDIR/skillspector.calls"
  [[ "$(jq -r .report <<<"$output")" == */lamiaskills-*.md ]]
}

@test "scan: url ext::sh e file:// rifiutati" {
  scan_run "ext::sh -c touch /tmp/x" json
  [ "$status" -eq 2 ]
  scan_run "file:///etc/passwd" json
  [ "$status" -eq 2 ]
  [ ! -e "$BATS_TEST_TMPDIR/skillspector.calls" ]
}

@test "scan: https url passato intatto" {
  scan_run "https://github.com/acme/skill.git" markdown
  [ "$status" -eq 0 ]
  grep -qF -- "scan https://github.com/acme/skill.git --no-llm" "$BATS_TEST_TMPDIR/skillspector.calls"
  [[ "$(jq -r .report <<<"$output")" == */skill.git-*.md ]]
}

@test "scan: formato xml rifiutato" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  scan_run "$BATS_TEST_TMPDIR/skill" xml
  [ "$status" -eq 2 ]
  [ ! -e "$BATS_TEST_TMPDIR/skillspector.calls" ]
}

@test "scan: skillspector non installato" {
  mkdir -p "$BATS_TEST_TMPDIR/skill"
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-scan "$BATS_TEST_TMPDIR/skill" json
  [ "$status" -eq 2 ]
  [[ "$(jq -r .error <<<"$output")" == *"non installato"* ]]
}

@test "install --yes: né uv né brew, rc 2 e nessun osascript" {
  make_stub osascript
  run --separate-stderr env PATH="$NOTOOLS_PATH" "$(command -v bash)" "$DEVBAR" run skillspector-install --yes
  [ "$status" -eq 2 ]
  [ -n "$(jq -r .error <<<"$output")" ]
  [ ! -e "$BATS_TEST_TMPDIR/osascript.calls" ]
}
