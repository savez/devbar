#!/usr/bin/env bash
# devbar: check strata (nuova versione di Strata). oMLX viene da Homebrew: è già in brew-outdated.

ENGINE_STRATA_MANIFEST="https://github.com/Niko1221/Strata/releases/latest/download/install-manifest.txt"

# _strata_latest: versione pubblicata per questo Mac, dal manifest che legge anche l'installer
# (righe "<piattaforma> <versione> <file> <sha256> <byte>").
_strata_latest() {
  local v
  v="$(curl -fsSL --connect-timeout 10 --max-time 30 "$ENGINE_STRATA_MANIFEST" 2>/dev/null |
    awk '{ sub(/\r$/, "") } $1 == "macos-arm64" { print $2; exit }')" || return 1
  [[ "$v" =~ ^[0-9]+(\.[0-9]+)+$ ]] || return 1
  echo "$v"
}

# check_strata [--force]: confronta la versione installata con quella pubblicata. La rete segue
# la cadenza di Homebrew (brewCheckHours); il confronto si rifà sempre, così un aggiornamento
# fatto a mano sparisce subito.
check_strata() {
  local force="${1:-}" installed latest extra
  _engine_bin strata >/dev/null || emit unconfigured 0 "strata non installato"
  installed="$(basename "$(readlink "$(_engine_strata_root)/terminal/current" 2>/dev/null)")" || installed=""
  [[ "$installed" =~ ^[0-9]+(\.[0-9]+)+$ ]] || emit error 0 "versione di Strata non riconosciuta"
  if [ "$force" = "--force" ] || ! cache_fresh strata-latest "$(brew_update_minutes)"; then
    if latest="$(_strata_latest)"; then
      jq -nc --arg v "$latest" '{latest:$v}' | cache_write strata-latest
    elif [ -f "$(devbar_cache_dir)/strata-latest.json" ]; then
      echo "devbar: versioni di Strata non raggiungibili, uso la cache" >&2
    else
      emit error 0 "versioni di Strata non raggiungibili"
    fi
  fi
  latest="$(cache_read strata-latest | jq -er '.latest | strings')" || emit error 0 "cache di Strata non valida"
  extra="$(jq -nc --arg i "$installed" --arg l "$latest" '{installed:$i,latest:$l}')"
  if [ "$installed" != "$latest" ] && [ "$(printf '%s\n%s\n' "$installed" "$latest" | sort -V | tail -n 1)" = "$latest" ]; then
    emit action 1 "Strata: nuova versione $latest" "[]" "$extra"
  fi
  emit ok 0 "Strata aggiornato" "[]" "$extra"
}
