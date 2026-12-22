#!/usr/bin/env bash
# devbar: AI setup per TokenEconomizer (vedi interfaccia in lib/ai/ai.sh).
# TokenEconomizer (github.com/microsoft/TokenEconomizer) non si installa più da devbar: nei dati
# di chi lo usava non ha dato vantaggi. Qui resta solo il rilevamento e la disinstallazione,
# così chi ce l'ha già può toglierlo.

DEVBAR_TE_PLUGIN="tokeneconomizer@tokeneconomizer"

# Presente = plugin abilitato in almeno un harness supportato (nessun clone richiesto).
ai_tokeneconomizer_installed() {
  local h
  for h in claude codex copilot; do
    [ "$(ai_tokeneconomizer_state "$h")" = installed ] && return 0
  done
  return 1
}

# Solo gli harness con installazione documentata nel README di TokenEconomizer.
ai_tokeneconomizer_supports() {
  case "$1" in claude | codex | copilot) return 0 ;; esac
  return 1
}

# Stato: claude da `claude plugin list --json` (plugin presente e abilitato);
# codex e copilot dal testo di `<cli> plugin list` (riga con l'id del plugin, non disabilitata).
# CLI assente o che fallisce: missing.
ai_tokeneconomizer_state() {
  local h="$1" out
  command -v "$h" >/dev/null 2>&1 || { echo missing; return 0; }
  case "$h" in
    claude)
      out="$(claude plugin list --json 2>/dev/null </dev/null || true)"
      if jq -e --arg id "$DEVBAR_TE_PLUGIN" 'any(.[]; .id == $id and .enabled == true)' <<<"$out" >/dev/null 2>&1; then
        echo installed
      else echo missing; fi
      ;;
    *)
      out="$("$h" plugin list 2>/dev/null </dev/null || true)"
      if grep -F "$DEVBAR_TE_PLUGIN" <<<"$out" | grep -qiv 'disabled'; then
        echo installed
      else echo missing; fi
      ;;
  esac
}

# Codex toglie con `plugin remove`, gli altri con `plugin uninstall` (README di TokenEconomizer).
_te_remove_verb() { if [ "$1" = codex ]; then echo remove; else echo uninstall; fi; }

ai_tokeneconomizer_uninstall_cmds() {
  local h
  echo "prima, in ogni repo che usi: /tokeneconomizer:toolprune restore (ripristina gli strumenti tolti; dopo la disinstallazione restano tolti)"
  for h in "$@"; do
    echo "$h plugin $(_te_remove_verb "$h") $DEVBAR_TE_PLUGIN"
    echo "$h: questa modifica non si può annullare da devbar (la fa la CLI di $h); il marketplace aggiunto resta"
  done
}

ai_tokeneconomizer_uninstall() {
  local h
  for h in "$@"; do
    command -v "$h" >/dev/null 2>&1 || { echo "devbar: $h non trovato nel PATH" >&2; return 1; }
    "$h" plugin "$(_te_remove_verb "$h")" "$DEVBAR_TE_PLUGIN" </dev/null || return 1
  done
}
