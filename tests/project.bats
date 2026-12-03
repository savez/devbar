#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
load helpers

setup() {
  setup_env
  make_stub rtk tokensave
  DEVBAR="$DEVBAR_REPO/bin/devbar"
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO"
  git -C "$REPO" init -q
  # tokensave finto: init crea .tokensave e gli hook, githooks crea solo gli hook
  rm -f "$BATS_TEST_TMPDIR/stubs/tokensave"
  cat >"$BATS_TEST_TMPDIR/stubs/tokensave" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$BATS_TEST_TMPDIR/tokensave.calls"
hooks="$(git rev-parse --git-path hooks)"
case "$1" in
  init)
    mkdir -p .tokensave "$hooks" "$(dirname "$(git rev-parse --git-path info/exclude)")"
    echo ".tokensave/" >>"$(git rev-parse --git-path info/exclude)"
    for h in post-checkout post-commit post-merge; do echo "# tokensave" >"$hooks/$h"; done ;;
  githooks)
    mkdir -p "$hooks"
    for h in post-checkout post-commit post-merge; do echo "# tokensave" >"$hooks/$h"; done ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/tokensave"
}

@test "project-status repo vuoto: 4 check, caveman e tokensave non ok con willWrite" {
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$status" -eq 0 ]
  [ "$(jq '.checks | length' <<<"$output")" -eq 5 ]
  [ "$(jq -r '[.checks[].tool] | join(",")' <<<"$output")" = "rtk,caveman,tokensave,tokeneconomizer,agents" ]
  [ "$(jq -r '.checks[] | select(.tool=="caveman") | .ok' <<<"$output")" = false ]
  [ "$(jq -r '.checks[] | select(.tool=="caveman") | .willWrite | length' <<<"$output")" -gt 0 ]
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .ok' <<<"$output")" = false ]
  [[ "$(jq -r '.checks[] | select(.tool=="tokensave") | .willWrite | join(" ")' <<<"$output")" == *".tokensave/"* ]]
  [ "$(jq -r '.path' <<<"$output")" = "$(cd "$REPO" && pwd -P)" ] || [ "$(jq -r '.path' <<<"$output")" = "$REPO" ]
}

@test "project-status rtk: ok con un harness installed" {
  export STUB_RTK_FIXTURE=show-all.txt
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(jq -r '.checks[] | select(.tool=="rtk") | .ok' <<<"$output")" = true ]
}

@test "project-apply senza --yes: nessun file creato" {
  run --separate-stderr "$DEVBAR" run project-apply "$REPO"
  [ "$status" -eq 0 ]
  [ "$(jq '.checks | length' <<<"$output")" -eq 5 ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  [ ! -e "$BATS_TEST_TMPDIR/tokensave.calls" ]
}

@test "project-apply --yes: tokensave init, regola caveman, stato ok" {
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 0 ]
  grep -q '^init --git-hook' "$BATS_TEST_TMPDIR/tokensave.calls"
  [ "$(grep -c '^install' "$BATS_TEST_TMPDIR/tokensave.calls" || true)" -eq 0 ]
  grep -q 'Respond terse like smart caveman' "$REPO/.cursor/rules/caveman.mdc"
  grep -q 'alwaysApply: true' "$REPO/.cursor/rules/caveman.mdc"
  grep -q 'trigger: always_on' "$REPO/.windsurf/rules/caveman.md"
  grep -q 'Respond terse' "$REPO/.clinerules/caveman.md"
  grep -qx '<!-- caveman-begin -->' "$REPO/AGENTS.md"
  grep -qx '<!-- caveman-end -->' "$REPO/.github/copilot-instructions.md"
  [ -f "$REPO/.opencode/AGENTS.md" ]
  [ "$(jq -r '.checks[] | select(.tool=="caveman") | .ok' <<<"$output")" = true ]
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .ok' <<<"$output")" = true ]
  [ -z "$(find "$REPO" -name '.devbar-write.*')" ]
}

@test "project-apply --yes due volte: nessuna nuova scrittura" {
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  before="$(cd "$REPO" && find . -path ./.git -prune -o -type f -exec stat -f '%m %N' {} + | sort | md5)"
  cp "$BATS_TEST_TMPDIR/tokensave.calls" "$BATS_TEST_TMPDIR/calls1"
  sleep 1.1
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 0 ]
  after="$(cd "$REPO" && find . -path ./.git -prune -o -type f -exec stat -f '%m %N' {} + | sort | md5)"
  [ "$before" = "$after" ]
  cmp "$BATS_TEST_TMPDIR/tokensave.calls" "$BATS_TEST_TMPDIR/calls1"
}

@test "caveman: AGENTS.md esistente, blocco aggiunto in coda e contenuto utente intatto" {
  printf '# Mio\n\nregola mia\n' >"$REPO/AGENTS.md"
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  [ "$(head -3 "$REPO/AGENTS.md")" = "$(printf '# Mio\n\nregola mia')" ]
  grep -qx '<!-- caveman-begin -->' "$REPO/AGENTS.md"
}

@test "caveman: blocco vecchio viene aggiornato, testo utente resta" {
  printf 'prima\n<!-- caveman-begin -->\nvecchio\n<!-- caveman-end -->\ndopo\n' >"$REPO/AGENTS.md"
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [[ "$(jq -r '.checks[] | select(.tool=="caveman") | .willWrite | join(" ")' <<<"$output")" == *AGENTS.md* ]]
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  [ "$(grep -c vecchio "$REPO/AGENTS.md" || true)" -eq 0 ]
  grep -qx prima "$REPO/AGENTS.md"
  grep -qx dopo "$REPO/AGENTS.md"
  grep -q 'Respond terse' "$REPO/AGENTS.md"
}

@test "caveman: marcatori danneggiati e symlink non vengono toccati" {
  printf 'x\n<!-- caveman-begin -->\nrotto\n' >"$REPO/AGENTS.md"
  printf 'mio\n' >"$REPO/real.md"
  mkdir -p "$REPO/.github"
  ln -s ../real.md "$REPO/.github/copilot-instructions.md"
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  # la parte caveman (marcatori danneggiati) non si tocca; il blocco tokensave è un'aggiunta a parte
  [ "$(head -3 "$REPO/AGENTS.md")" = "$(printf 'x\n<!-- caveman-begin -->\nrotto')" ]
  [ "$(grep -c 'caveman-end' "$REPO/AGENTS.md" || true)" -eq 0 ]
  [ "$(cat "$REPO/real.md")" = mio ]
  [ -L "$REPO/.github/copilot-instructions.md" ]
}

@test "tokensave: indice presente ma hook assente: solo githooks --local" {
  mkdir -p "$REPO/.tokensave"
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  grep -q '^githooks on --local' "$BATS_TEST_TMPDIR/tokensave.calls"
  [ "$(grep -c '^init' "$BATS_TEST_TMPDIR/tokensave.calls" || true)" -eq 0 ]
}

@test "dir non repo git: rc 2" {
  mkdir -p "$BATS_TEST_TMPDIR/plain"
  run "$DEVBAR" run project-status "$BATS_TEST_TMPDIR/plain"
  [ "$status" -eq 2 ]
  [[ "$output" == *"non è un repo git"* ]]
  run "$DEVBAR" run project-apply "$BATS_TEST_TMPDIR/nope" --yes
  [ "$status" -eq 2 ]
  [[ "$output" == *"non è un repo git"* ]]
}

@test "tokensave willWrite copre ogni percorso scritto dallo stub (percorsi assoluti)" {
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  ww="$(jq -r '.checks[] | select(.tool=="tokensave") | .willWrite[]' <<<"$output")"
  while IFS= read -r p; do [[ "$p" == /* ]]; done <<<"$ww"
  "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1
  root="$(git -C "$REPO" rev-parse --show-toplevel)"
  for rel in .git/hooks/post-checkout .git/hooks/post-commit .git/hooks/post-merge .git/info/exclude; do
    grep -qxF "$root/$rel" <<<"$ww"
  done
  grep -qxF "$root/.tokensave/" <<<"$ww"
}

@test "tokensave: un solo hook mancante -> nohook, willWrite elenca i tre hook" {
  mkdir -p "$REPO/.tokensave" "$REPO/.git/hooks"
  echo "# tokensave" >"$REPO/.git/hooks/post-commit"
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .ok' <<<"$output")" = false ]
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .willWrite | length' <<<"$output")" -eq 3 ]
}

# PATH senza tokensave (né quello reale): stub, git, jq e sistema.
no_tokensave_path() {
  rm -f "$BATS_TEST_TMPDIR/stubs/tokensave"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -sf "$(command -v jq)" "$BATS_TEST_TMPDIR/bin/jq"
  ln -sf "$(command -v git)" "$BATS_TEST_TMPDIR/bin/git"
  printf '%s' "$BATS_TEST_TMPDIR/stubs:$DEVBAR_REPO/tests/stubs:$BATS_TEST_TMPDIR/bin:/usr/bin:/bin"
}

@test "project-status senza tokensave: non ok, 'tokensave non installato', niente willWrite" {
  PATH="$(no_tokensave_path)" run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$status" -eq 0 ]
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .ok' <<<"$output")" = false ]
  [[ "$(jq -r '.checks[] | select(.tool=="tokensave") | .detail' <<<"$output")" == *"tokensave non installato"* ]]
  [ "$(jq -r '.checks[] | select(.tool=="tokensave") | .willWrite | length' <<<"$output")" -eq 0 ]
}

@test "project-apply --yes senza tokensave: rc 3, nessun file scritto" {
  PATH="$(no_tokensave_path)" run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 3 ]
  [[ "$(jq -r .error <<<"$output")" == *"tokensave non installato"* ]]
  [ ! -e "$REPO/AGENTS.md" ]
  [ ! -e "$REPO/.cursor" ]
  [ ! -e "$REPO/.tokensave" ]
}

@test "project-status tokensave: il dettaglio avvisa sugli hook git esistenti" {
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [[ "$(jq -r '.checks[] | select(.tool=="tokensave") | .detail' <<<"$output")" == *"core.hooksPath"* ]]
}

# --- TokenEconomizer per repo ---

te_repo_setup() { # te_repo_setup <enabled: true|false>: clone finto con `te` che risponde da env
  make_stub claude
  export CLAUDE_CONFIG_DIR="$HOME/.claude" TE_ENABLED="$1"
  TE_CLONE="$BATS_TEST_TMPDIR/te-clone"
  mkdir -p "$TE_CLONE/plugin/scripts" "$CLAUDE_CONFIG_DIR/plugins" "$HOME/.tokeneconomizer/repos/r-1/claude"
  cat >"$TE_CLONE/plugin/scripts/te" <<'TE'
#!/bin/sh
echo "$*" >>"$BATS_TEST_TMPDIR/te.calls"
case "$3 $4" in
  "config show") printf '{"enabled": %s}\n' "$TE_ENABLED" ;;
  "status --json") printf '{"state":"%s"}\n' "$HOME/.tokeneconomizer/repos/r-1/claude" ;;
  "config set") : ;;
esac
TE
  chmod +x "$TE_CLONE/plugin/scripts/te"
  jq -nc --arg p "$TE_CLONE" '{tokeneconomizer:{source:{source:"directory",path:$p}}}' \
    >"$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json"
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-te-enabled.json
}

te_check() { jq -c '.checks[] | select(.tool=="tokeneconomizer")' <<<"$output"; }

@test "project-status: TokenEconomizer non installato" {
  export DEVBAR_TE_DIR="$BATS_TEST_TMPDIR/nessun-clone"
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(te_check | jq -r .ok)" = false ]
  [[ "$(te_check | jq -r .detail)" == *"non installato"* ]]
  [ "$(te_check | jq '.willWrite | length')" -eq 0 ]
}

@test "project-status: TokenEconomizer acceso sul repo" {
  te_repo_setup true
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(te_check | jq -r .ok)" = true ]
  [ "$(te_check | jq -r .detail)" = "attivo su questo repo" ]
  grep -q -- "--cwd .* config show" "$BATS_TEST_TMPDIR/te.calls"
}

@test "project-status: TokenEconomizer spento sul repo, willWrite = config del repo" {
  te_repo_setup false
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(te_check | jq -r .ok)" = false ]
  [ "$(te_check | jq -r .detail)" = "spento su questo repo" ]
  [ "$(te_check | jq -r '.willWrite[0]')" = "$HOME/.tokeneconomizer/repos/r-1/config.json" ]
}

@test "project-status: plugin in nessun harness -> non ok, niente da scrivere" {
  te_repo_setup false
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-none.json
  run --separate-stderr "$DEVBAR" run project-status "$REPO"
  [ "$(te_check | jq -r .ok)" = false ]
  [[ "$(te_check | jq -r .detail)" == *"nessun harness"* ]]
  [ "$(te_check | jq '.willWrite | length')" -eq 0 ]
}

@test "project-apply --yes: accende TokenEconomizer sul repo e lo registra" {
  te_repo_setup false
  export STUB_RTK_FIXTURE=show-all.txt
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 0 ]
  grep -q -- "--cwd .* config set enabled=on" "$BATS_TEST_TMPDIR/te.calls"
}

@test "project-apply --yes: TokenEconomizer già acceso, nessun config set" {
  te_repo_setup true
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 0 ]
  ! grep -q "config set" "$BATS_TEST_TMPDIR/te.calls"
}

@test "project-apply --yes: te che fallisce -> rc 2" {
  te_repo_setup false
  sed -i '' 's#"config set") : ;;#"config set") exit 1 ;;#' "$TE_CLONE/plugin/scripts/te"
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 2 ]
}

@test "project-apply --yes: plugin in nessun harness, nessun config set (il piano non lo mostrava)" {
  te_repo_setup false
  export STUB_CLAUDE_PLUGIN_FIXTURE=plugins-none.json
  run --separate-stderr "$DEVBAR" run project-apply "$REPO" --yes
  [ "$status" -eq 0 ]
  ! grep -q "config set" "$BATS_TEST_TMPDIR/te.calls"
}

# --- check agents: AGENTS.md con le regole tokensave e symlink CLAUDE.md ---

agents_check() { "$DEVBAR" run project-status "$REPO" | jq -c '.checks[] | select(.tool=="agents")'; }
agents_writes() { jq -r '.willWrite | join(" ")' <<<"$1"; }
block() { printf '<!-- devbar:tokensave:begin -->\n%s\n<!-- devbar:tokensave:end -->\n' "$(cat "$DEVBAR_REPO/lib/project/tokensave-rule.md")"; }

@test "agents: repo vuoto, senza claude in config: scrive solo AGENTS.md" {
  c="$(agents_check)"
  [ "$(jq -r .ok <<<"$c")" = false ]
  [ "$(agents_writes "$c")" = "AGENTS.md" ]
}

@test "agents: con claude in config e CLAUDE.md reale: AGENTS.md e CLAUDE.md" {
  write_config '{"harnesses":["claude"]}'
  printf '# mio\n' >"$REPO/CLAUDE.md"
  [ "$(agents_writes "$(agents_check)")" = "AGENTS.md CLAUDE.md" ]
}

@test "agents: tutto a posto (blocco aggiornato, CLAUDE.md symlink ad AGENTS.md)" {
  write_config '{"harnesses":["claude"]}'
  { printf '# mio\n\n'; block; } >"$REPO/AGENTS.md"
  ln -s AGENTS.md "$REPO/CLAUDE.md"
  c="$(agents_check)"
  [ "$(jq -r .ok <<<"$c")" = true ]
  [ "$(agents_writes "$c")" = "" ]
}

@test "agents: CLAUDE.md symlink altrove e file diversi: segnalati, nessuna scrittura per CLAUDE.md" {
  write_config '{"harnesses":["claude"]}'
  { printf '# mio\n\n'; block; } >"$REPO/AGENTS.md"
  ln -s altro.md "$REPO/CLAUDE.md"
  c="$(agents_check)"
  [ "$(agents_writes "$c")" = "" ]
  [[ "$(jq -r .detail <<<"$c")" == *"CLAUDE.md"* ]]
  rm "$REPO/CLAUDE.md"; printf 'diverso\n' >"$REPO/CLAUDE.md"
  c="$(agents_check)"
  [ "$(agents_writes "$c")" = "" ]
  [[ "$(jq -r .detail <<<"$c")" == *"diversi"* ]]
}

# PATH senza tokensave: le cartelle che lo contengono si sostituiscono con link a tutto il resto.
path_without_tokensave() {
  local d f out="" shim="$BATS_TEST_TMPDIR/shim" IFS=:
  mkdir -p "$shim"
  for d in $PATH; do
    if [ -x "$d/tokensave" ]; then
      for f in "$d"/*; do [ "$(basename "$f")" = tokensave ] || ln -sf "$f" "$shim/$(basename "$f")" 2>/dev/null || true; done
      case ":$out:" in *":$shim:"*) ;; *) out="$out:$shim" ;; esac
    else out="$out:$d"; fi
  done
  printf '%s' "${out#:}"
}

@test "agents: tokensave non attivo (né binario né indice): ok, niente da scrivere" {
  rm -f "$BATS_TEST_TMPDIR/stubs/tokensave"
  P="$(path_without_tokensave)"
  c="$(PATH="$P" "$DEVBAR" run project-status "$REPO" | jq -c '.checks[] | select(.tool=="agents")')"
  [ "$(jq -r .ok <<<"$c")" = true ]
  [ "$(agents_writes "$c")" = "" ]
}

# --- apply agents ---

apply() { "$DEVBAR" run project-apply "$REPO" --yes >/dev/null 2>&1; }
ts_blocks() { grep -cxF '<!-- devbar:tokensave:begin -->' "$1" || true; }

@test "apply agents: repo vuoto, claude in config: AGENTS.md col blocco e CLAUDE.md symlink" {
  write_config '{"harnesses":["claude"]}'
  apply
  [ "$(ts_blocks "$REPO/AGENTS.md")" -eq 1 ]
  [ "$(readlink "$REPO/CLAUDE.md")" = AGENTS.md ]
}

@test "apply agents: CLAUDE.md reale senza AGENTS.md: contenuto sotto il blocco, backup nel journal, poi symlink" {
  write_config '{"harnesses":["claude"]}'
  printf '# regole mie\nnon perdere\n' >"$REPO/CLAUDE.md"
  apply
  [ -L "$REPO/CLAUDE.md" ]
  [ "$(ts_blocks "$REPO/AGENTS.md")" -eq 1 ]
  grep -q 'non perdere' "$REPO/AGENTS.md"
  # il blocco viene prima del contenuto spostato
  [ "$(grep -n 'devbar:tokensave:begin' "$REPO/AGENTS.md" | cut -d: -f1)" -lt "$(grep -n 'non perdere' "$REPO/AGENTS.md" | cut -d: -f1)" ]
  "$DEVBAR" journal | jq -e '[.entries[].files[] | select(.path | endswith("/CLAUDE.md")) | select(.existed == true)] | length > 0' >/dev/null
}

@test "apply agents: CLAUDE.md col blocco già dentro: spostandolo non si duplica" {
  write_config '{"harnesses":["claude"]}'
  { printf 'mio\n\n'; cat <<'B'
<!-- devbar:tokensave:begin -->
vecchio
<!-- devbar:tokensave:end -->
B
  } >"$REPO/CLAUDE.md"
  apply
  [ "$(ts_blocks "$REPO/AGENTS.md")" -eq 1 ]
  ! grep -q vecchio "$REPO/AGENTS.md"
  grep -q '^mio' "$REPO/AGENTS.md"
}

@test "apply agents: AGENTS.md senza blocco: blocco aggiunto, testo utente intatto" {
  printf '# mio\n\ntesto\n' >"$REPO/AGENTS.md"
  apply
  [ "$(ts_blocks "$REPO/AGENTS.md")" -eq 1 ]
  [ "$(head -3 "$REPO/AGENTS.md")" = "$(printf '# mio\n\ntesto')" ]
  [ ! -e "$REPO/CLAUDE.md" ]   # claude non in config
}

@test "apply agents: due file identici: CLAUDE.md diventa symlink" {
  write_config '{"harnesses":["claude"]}'
  printf '# uguale\n' >"$REPO/AGENTS.md"; cp "$REPO/AGENTS.md" "$REPO/CLAUDE.md"
  apply
  [ "$(readlink "$REPO/CLAUDE.md")" = AGENTS.md ]
  grep -q '# uguale' "$REPO/AGENTS.md"
}

@test "apply agents: file diversi e symlink altrove: CLAUDE.md non toccato" {
  write_config '{"harnesses":["claude"]}'
  printf '# a\n' >"$REPO/AGENTS.md"; printf '# b\n' >"$REPO/CLAUDE.md"
  apply
  [ ! -L "$REPO/CLAUDE.md" ] && [ "$(cat "$REPO/CLAUDE.md")" = '# b' ]
  rm "$REPO/CLAUDE.md"; ln -s altro.md "$REPO/CLAUDE.md"
  apply
  [ "$(readlink "$REPO/CLAUDE.md")" = altro.md ]
}

@test "apply agents: due --yes di fila, la seconda non cambia nulla" {
  write_config '{"harnesses":["claude"]}'
  printf '# regole mie\n' >"$REPO/CLAUDE.md"
  apply
  a="$(cksum <"$REPO/AGENTS.md")"; l="$(readlink "$REPO/CLAUDE.md")"
  apply
  [ "$(cksum <"$REPO/AGENTS.md")" = "$a" ]
  [ "$(readlink "$REPO/CLAUDE.md")" = "$l" ]
  [ "$(ts_blocks "$REPO/AGENTS.md")" -eq 1 ]
  [ "$("$DEVBAR" run project-status "$REPO" | jq -r '.checks[] | select(.tool=="agents") | .ok')" = true ]
}
