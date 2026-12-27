#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  export DEVBAR_INFO_PLIST="$BATS_TEST_TMPDIR/Info.plist" DEVBAR_UPDATE_DELAY=0
  export LAUNCHCTL="$BATS_TEST_TMPDIR/stubs/launchctl"
  printf '#!/bin/sh\necho "$*" >>"%s/launchctl.calls"\n' "$BATS_TEST_TMPDIR" >"$LAUNCHCTL"
  chmod +x "$LAUNCHCTL"
  plist "$DEVBAR_INFO_PLIST" 0.22.0
}

plist() {
  mkdir -p "$(dirname "$1")"
  rm -f "$1"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $2" "$1" >/dev/null
}

# release <versione> <rc di install.sh> [sha]: zip con un install.sh finto, e curl che lo serve.
release() {
  local d="$BATS_TEST_TMPDIR/rel" sha
  rm -rf "$d"; mkdir -p "$d/s"
  plist "$d/s/devbar.app/Contents/Info.plist" "$1"
  printf 'ps -o pgid= -p $$ >"%s/pgid"\necho installato >"%s/installed"\nexit %s\n' "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" "$2" >"$d/s/install.sh"
  (cd "$d/s" && zip -qry ../r.zip .)
  sha="${3:-$(shasum -a 256 "$d/r.zip" | cut -d' ' -f1)}"
  echo "{\"tag_name\":\"v$1\",\"assets\":[{\"name\":\"devbar-$1.zip\",\"digest\":\"sha256:$sha\"}]}" >"$d/api.json"
  cat >"$BATS_TEST_TMPDIR/stubs/curl" <<STUB
#!/bin/sh
echo x >>"$BATS_TEST_TMPDIR/curl.calls"
while [ \$# -gt 0 ]; do [ "\$1" = -o ] && { cp "$d/r.zip" "\$2"; exit; }; shift; done
cat "$d/api.json"
STUB
}

wait_for() { local i; for i in $(seq 50); do [ -e "$1" ] && return 0; sleep 0.1; done; return 1; }

@test "devbar: release nuova, poi dalla cache; build locale -> unconfigured" {
  release 0.100.0 0
  run --separate-stderr "$DEVBAR" check devbar
  [ "$status" -eq 0 ]
  schema_ok devbar "$output"
  [ "$(jq -c '[.count,.installed,.latest]' <<<"$output")" = '[1,"0.22.0","0.100.0"]' ]
  plist "$DEVBAR_INFO_PLIST" 0.100.0
  run --separate-stderr "$DEVBAR" check devbar
  [ "$status" -eq 1 ]
  [ "$(wc -l <"$BATS_TEST_TMPDIR/curl.calls" | tr -d ' ')" = 1 ]
  plist "$DEVBAR_INFO_PLIST" 0.0.412
  run --separate-stderr "$DEVBAR" check devbar
  [ "$status" -eq 3 ]
}

@test "devbar: release senza zip (build in corso) non viene proposta" {
  release 0.23.0 0
  echo '{"tag_name":"v0.23.0","assets":[]}' >"$BATS_TEST_TMPDIR/rel/api.json"
  run --separate-stderr "$DEVBAR" check devbar
  [ "$status" -eq 2 ]
}

@test "self-update: senza --yes solo il piano; con --yes installa" {
  release 0.23.0 0
  run --separate-stderr "$DEVBAR" run self-update
  [ "$status" -eq 0 ]
  [ "$(jq -r .plan <<<"$output")" = true ]
  sleep 0.3
  [ ! -e "$BATS_TEST_TMPDIR/installed" ]
  run --separate-stderr "$DEVBAR" run self-update --yes
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.version,.started]' <<<"$output")" = '["0.23.0",true]' ]
  wait_for "$BATS_TEST_TMPDIR/installed"
  # gruppo a sé: launchd chiude l'app con tutto il suo gruppo di processi
  [ "$(cat "$BATS_TEST_TMPDIR/pgid")" != "$(ps -o pgid= -p $$)" ]
  [ ! -e "$BATS_TEST_TMPDIR/launchctl.calls" ]
}

@test "self-update: SHA-256 diverso o versione non più nuova -> non installa" {
  release 0.23.0 0 "$(printf '0%.0s' $(seq 64))"
  run --separate-stderr "$DEVBAR" run self-update --yes
  [ "$status" -eq 2 ]
  [[ "$(jq -r .error <<<"$output")" == *SHA-256* ]]
  release 0.22.0 0
  run --separate-stderr "$DEVBAR" run self-update --yes
  [ "$status" -eq 2 ]
  sleep 0.3
  [ ! -e "$BATS_TEST_TMPDIR/installed" ]
}

@test "self-update: install.sh fallito -> torna la versione di prima e si riapre" {
  release 0.23.0 1
  mkdir -p "$HOME/Applications/devbar.app.old"
  run --separate-stderr "$DEVBAR" run self-update --yes
  [ "$status" -eq 0 ]
  wait_for "$BATS_TEST_TMPDIR/launchctl.calls"
  [ -d "$HOME/Applications/devbar.app" ]
  grep -q "^bootstrap gui/" "$BATS_TEST_TMPDIR/launchctl.calls"
}
