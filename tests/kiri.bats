#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  make_stub kiri docker open
  DEVBAR="$DEVBAR_REPO/bin/devbar"
}

@test "kiri: sveglio con 2 container (docker punta al socket di Kiri)" {
  export STUB_KIRI_ENGINE_FIXTURE=status-awake.json STUB_DOCKER_PS_FIXTURE=ps-three.json STUB_DOCKER_STATS_FIXTURE=stats-two.json
  run --separate-stderr "$DEVBAR" check kiri
  [ "$status" -eq 1 ]
  [ "$(jq -r .count <<<"$output")" = 1 ]
  [ "$(jq -r .engine.state <<<"$output")" = awake ]
  [ "$(jq -r .engine.memoryBytes <<<"$output")" = 8589934592 ]
  [ "$(jq -r '.containers|length' <<<"$output")" = 3 ]
  grep -q -- "-H unix:///Users/example/.kiri/run/docker.sock stats" "$BATS_TEST_TMPDIR/docker.calls"
  schema_ok kiri "$output"
}

@test "kiri 0.3.4: state \"running\" vale sveglio, i container ci sono" {
  export STUB_KIRI_ENGINE_FIXTURE=status-running-034.json STUB_DOCKER_PS_FIXTURE=ps-three.json STUB_DOCKER_STATS_FIXTURE=stats-two.json
  run --separate-stderr "$DEVBAR" check kiri
  [ "$(jq -r .engine.state <<<"$output")" = awake ]
  [ "$(jq -r .engine.containersStopped <<<"$output")" = 1 ]
  [ "$(jq -r '.containers|length' <<<"$output")" = 3 ]
  [ "$(jq -r .summary <<<"$output")" = "Kiri attivo, 2 container" ]
}

@test "kiri: in pausa -> docker mai chiamato (non sveglia la VM)" {
  export STUB_KIRI_ENGINE_FIXTURE=status-asleep.json STUB_DOCKER_PS_FIXTURE=ps-three.json STUB_DOCKER_STATS_FIXTURE=stats-two.json
  run --separate-stderr "$DEVBAR" check kiri
  [ "$(jq -r .count <<<"$output")" = 1 ]
  [ "$(jq -r .engine.state <<<"$output")" = asleep ]
  [ "$(jq -c .containers <<<"$output")" = "[]" ]
  [ ! -e "$BATS_TEST_TMPDIR/docker.calls" ]
}

@test "kiri: spento (rc 1 con JSON) e demone assente (nessun JSON)" {
  export STUB_KIRI_ENGINE_FIXTURE=status-stopped.json STUB_KIRI_ENGINE_RC=1
  run --separate-stderr "$DEVBAR" check kiri
  [ "$(jq -r .count <<<"$output")" = 0 ]
  [ "$(jq -r .engine.state <<<"$output")" = stopped ]
  export STUB_KIRI_ENGINE_FIXTURE= STUB_KIRI_ENGINE_RC=1
  run --separate-stderr "$DEVBAR" check kiri
  [ "$(jq -r .count <<<"$output")" = 0 ]
  [ "$(jq -r .summary <<<"$output")" = "Kiri spento" ]
  [ ! -e "$BATS_TEST_TMPDIR/docker.calls" ]
}

@test "kiri: non installato -> unconfigured; formato cambiato -> error" {
  rm "$BATS_TEST_TMPDIR/stubs/kiri"
  run --separate-stderr "$DEVBAR" check kiri
  [ "$status" -eq 3 ]
  make_stub kiri
  export STUB_KIRI_ENGINE_FIXTURE=../colima/list-running.json
  run --separate-stderr "$DEVBAR" check kiri
  [ "$status" -eq 2 ]
}

@test "kiri: trovato in ~/.kiri/bin anche fuori dal PATH" {
  rm "$BATS_TEST_TMPDIR/stubs/kiri"
  mkdir -p "$HOME/.kiri/bin"
  ln -s "$DEVBAR_REPO/tests/stubs/_stub" "$HOME/.kiri/bin/kiri"
  run in_common "source '$DEVBAR_REPO/lib/checks/kiri.sh'; kiri_bin"
  [ "$output" = "$HOME/.kiri/bin/kiri" ]
}

@test "kiri-open apre Kiri.app" {
  run "$DEVBAR" run kiri-open
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/open.calls")" = "-a Kiri" ]
}

@test "azioni kiri: start, stop, container-stop usano il binario kiri" {
  run "$DEVBAR" run kiri-start
  run "$DEVBAR" run kiri-stop
  run "$DEVBAR" run kiri-container-stop abc123
  run "$DEVBAR" run kiri-container-start abc123
  run "$DEVBAR" run kiri-container-stop ';rm'
  [ "$status" -eq 2 ]
  [ "$(cat "$BATS_TEST_TMPDIR/kiri.calls")" = "$(printf 'engine start\nengine stop\nstop abc123\ncontainer start abc123')" ]
}
