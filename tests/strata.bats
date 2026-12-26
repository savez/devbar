#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  T="$HOME/.local/share/strata/terminal"
}

install_strata() {
  mkdir -p "$T/$1/bin"
  printf '#!/bin/sh\n' >"$T/$1/bin/strata"
  chmod +x "$T/$1/bin/strata"
  ln -sfn "$T/$1" "$T/current"
}

# curl finto: manifest con la versione $1 per il Mac, un'altra per Linux.
manifest() {
  printf '#!/bin/sh\necho x >>"%s/curl.calls"\nprintf "linux-x86_64 9.9.9 a b 1\\nmacos-arm64 %s a b 1\\r\\n"\n' \
    "$BATS_TEST_TMPDIR" "$1" >"$BATS_TEST_TMPDIR/stubs/curl"
}

@test "strata: non installato -> unconfigured, nessuna rete" {
  manifest 0.1.97
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 3 ]
  [ ! -e "$BATS_TEST_TMPDIR/curl.calls" ]
}

@test "strata: versione nuova (0.1.100 > 0.1.96), poi aggiornato a mano senza rifare la rete" {
  install_strata 0.1.96
  manifest 0.1.100
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 0 ]
  schema_ok strata "$output"
  [ "$(jq -c '[.count,.installed,.latest]' <<<"$output")" = '[1,"0.1.96","0.1.100"]' ]
  install_strata 0.1.100
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 1 ]
  [ "$(wc -l <"$BATS_TEST_TMPDIR/curl.calls" | tr -d ' ')" = 1 ]
}

@test "strata: installata più recente della pubblicata -> ok" {
  install_strata 0.1.98
  manifest 0.1.97
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 1 ]
}

@test "strata: senza rete errore, con la cache vecchia si usa quella" {
  install_strata 0.1.96
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 2 ]
  manifest 0.1.97
  run --separate-stderr "$DEVBAR" check strata
  [ "$status" -eq 0 ]
  printf '#!/bin/sh\nexit 6\n' >"$BATS_TEST_TMPDIR/stubs/curl"
  run --separate-stderr "$DEVBAR" check strata --force
  [ "$status" -eq 0 ]
}
