#!/usr/bin/env bash
# devbar: Code Mode di Claude Code (CLAUDE_CODE_EXPERIMENTAL_CODE_MODE, solo globale).
# Docs: https://code.claude.com/docs/en/code-mode. Claude Code ignora la variabile nei file di
# progetto: si imposta solo in ~/.claude/settings.json, chiave `env`.

_CODE_MODE_VAR=CLAUDE_CODE_EXPERIMENTAL_CODE_MODE

_code_mode_settings() { printf '%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; }

# action_code_mode <status|on|off> [--yes]
# status: {enabled, settingsValid, claudeFound, version}. enabled = env vale "1" in settings.json
# (la shell non si legge da qui). on/off senza --yes: il piano; con --yes scrive la chiave `env`
# (altre chiavi preservate; off la toglie, e toglie `env` se resta vuoto). Mai su un JSON non valido.
action_code_mode() {
  local what="${1:-}" yes="${2:-}" f ver="" found=false valid=true enabled=false filter msg
  f="$(_code_mode_settings)"
  case "$what" in
    status | on | off) ;;
    *) echo "uso: devbar run code-mode <status|on|off> [--yes]" >&2; return 2 ;;
  esac
  if [ -e "$f" ] && ! jq -e 'type == "object"' "$f" >/dev/null 2>&1; then valid=false; fi
  if [ "$what" = status ]; then
    if command -v claude >/dev/null 2>&1 || [ -x "$HOME/.local/bin/claude" ]; then
      found=true
      ver="$(claude --version 2>/dev/null </dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
    fi
    if [ "$valid" = true ] && [ -f "$f" ]; then
      enabled="$(jq -r --arg v "$_CODE_MODE_VAR" '(.env[$v] // "") == "1"' "$f")"
    fi
    jq -nc --argjson e "$enabled" --argjson v "$valid" --argjson c "$found" --arg ver "$ver" \
      '{enabled:$e, settingsValid:$v, claudeFound:$c, version:(if $ver == "" then null else $ver end)}'
    return 0
  fi
  if [ "$valid" = false ]; then
    jq -nc --arg f "$f" '{status:"error",error:("settings.json non valido: " + $f + " (non modificato)")}'
    return 2
  fi
  # shellcheck disable=SC2016 # filtri jq, $v è una variabile jq
  if [ "$what" = on ]; then
    msg="imposta env.$_CODE_MODE_VAR = \"1\" in $f"
    filter='.env = ((.env // {}) + {($v): "1"})'
  else
    msg="toglie env.$_CODE_MODE_VAR da $f"
    filter='del(.env[$v]) | if ((.env // {}) | length) == 0 then del(.env) else . end'
  fi
  if [ "$yes" != "--yes" ]; then
    jq -nc --arg m "$msg" '{plan:true, commands:[$m, "vale per le nuove sessioni di Claude Code (2.1.323 o successivo)"]}'
    return 0
  fi
  { if [ -f "$f" ]; then cat "$f"; else echo '{}'; fi; } | jq --arg v "$_CODE_MODE_VAR" "$filter" | devbar_write_file "$f" || return 2
  jq -nc --arg w "$what" '{applied:true, value:$w}'
}
