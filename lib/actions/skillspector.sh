#!/usr/bin/env bash
# devbar: azioni SkillSpector (scanner di sicurezza per skill e plugin).

# skillspector_bin: percorso del binario skillspector. `uv tool install` lo mette in ~/.local/bin,
# fuori dal PATH di un LaunchAgent: prima il PATH (gli stub dei test vincono), poi quella cartella.
skillspector_bin() {
  command -v skillspector 2>/dev/null && return 0
  [ -x "$HOME/.local/bin/skillspector" ] && { echo "$HOME/.local/bin/skillspector"; return 0; }
  return 1
}

# action_skillspector_status: {installed, uv, brew}, rc 0. uv e brew dicono se l'installazione è possibile.
action_skillspector_status() {
  local installed=false uv=false brew=false
  skillspector_bin >/dev/null && installed=true
  command -v uv >/dev/null 2>&1 && uv=true
  command -v brew >/dev/null 2>&1 && brew=true
  jq -nc --argjson i "$installed" --argjson u "$uv" --argjson b "$brew" '{installed:$i,uv:$u,brew:$b}'
}

SKILLSPECTOR_REPO_URL="git+https://github.com/NVIDIA/skillspector.git"

# _skillspector_error <msg>: errore azione, {"error":...} su stdout.
_skillspector_error() { jq -nc --arg e "$1" '{error:$e}'; }

# action_skillspector_install [--yes [--here]]: installa skillspector con uv (Python 3.13).
# Senza --yes: piano (brew install uv solo se uv manca). --yes apre il terminale, che rilancia
# `devbar run skillspector-install --yes --here`: quello esegue i comandi.
action_skillspector_install() {
  local yes=false here=false a rc=0 inst=false have_uv=false
  local uv_cmd="uv tool install --python 3.13 $SKILLSPECTOR_REPO_URL"
  for a in "$@"; do
    case "$a" in --yes) yes=true ;; --here) here=true ;; esac
  done
  command -v uv >/dev/null 2>&1 && have_uv=true
  if [ "$have_uv" = false ] && ! command -v brew >/dev/null 2>&1; then
    _skillspector_error "servono uv o Homebrew per installare skillspector"
    return 2
  fi
  if [ "$yes" = false ]; then
    if [ "$have_uv" = true ]; then
      jq -nc --arg c "$uv_cmd" '{tool:"skillspector",plan:true,commands:[$c]}'
    else
      jq -nc --arg c "$uv_cmd" '{tool:"skillspector",plan:true,commands:["brew install uv",$c]}'
    fi
    return 0
  fi
  if [ "$here" = false ]; then
    open_in_terminal "$DEVBAR_ROOT/bin/devbar" run skillspector-install --yes --here >/dev/null ||
      { _skillspector_error "apertura del terminale fallita"; return 2; }
    jq -nc '{tool:"skillspector",terminal:true}'
    return 0
  fi
  if [ "$have_uv" = false ]; then
    brew install uv >&2 || rc=$?
    [ "$rc" -eq 0 ] || { _skillspector_error "brew install uv fallito (rc $rc)"; return 2; }
  fi
  uv tool install --python 3.13 "$SKILLSPECTOR_REPO_URL" >&2 || rc=$?
  [ "$rc" -eq 0 ] || { _skillspector_error "installazione skillspector fallita (rc $rc)"; return 2; }
  skillspector_bin >/dev/null && inst=true
  jq -nc --argjson i "$inst" '{tool:"skillspector",installed:$i}'
}

# _skillspector_fail <msg>: errore azione e rc 2 (da usare come `_skillspector_fail "..."; return`).
_skillspector_fail() { _skillspector_error "$1"; return 2; }

# action_skillspector_scan <input> <formato>: scansiona (sempre --no-llm) una cartella, un file o un URL
# git e salva il report nel formato scelto (json|markdown|sarif). Emette percorso del report, punteggio,
# gravità, raccomandazione, numero di finding ed exit di skillspector. Exit 1 (rischio sopra soglia)
# è un esito valido: rc 0. Errori: {"error":...}, rc 2.
action_skillspector_scan() {
  local input="${1:-}" format="${2:-}" bin ext target dir slug tmp rc=0 report
  case "$format" in
    json) ext=json ;;
    markdown) ext=md ;;
    sarif) ext=sarif ;;
    *) _skillspector_fail "formato non valido: $format (json, markdown o sarif)"; return ;;
  esac
  bin="$(skillspector_bin)" || { _skillspector_fail "skillspector non installato"; return; }
  # Input: URL git (http://, https://, git@) oppure percorso esistente reso assoluto. Mai un'opzione:
  # un percorso assoluto non inizia per "-", un URL inizia per schema; il resto è rifiutato.
  if [[ "$input" =~ ^(https?://|git@)[^[:space:]]+$ ]]; then
    target="$input"
  elif [ -n "$input" ] && [ -d "$input" ]; then
    target="$(cd "$input" && pwd -P)" || { _skillspector_fail "percorso non leggibile: $input"; return; }
  elif [ -n "$input" ] && [ -f "$input" ]; then
    dir="$(cd "$(dirname "$input")" && pwd -P)" || { _skillspector_fail "percorso non leggibile: $input"; return; }
    target="$dir/$(basename "$input")"
  else
    _skillspector_fail "input non valido: serve un percorso esistente o un URL https://, http:// o git@"
    return
  fi
  # Slug dall'ultimo componente, ridotto a [A-Za-z0-9._-].
  slug="${target%/}"
  slug="${slug##*/}"
  slug="$(printf '%s' "$slug" | LC_ALL=C tr -cd 'A-Za-z0-9._-')"
  [ -n "$slug" ] || slug=scan
  dir="$HOME/Library/Application Support/devbar/skillspector"
  mkdir -p "$dir" || { _skillspector_fail "cartella dei report non creabile: $dir"; return; }
  report="$dir/$slug-$(date +%Y%m%d-%H%M%S).$ext"
  tmp="$(mktemp -d)" || { _skillspector_fail "cartella temporanea non creabile"; return; }
  local args=(scan "$target" --no-llm --format json --output "$tmp/summary.json")
  [ "$format" = json ] || args+=(--report "$format=$report")
  "$bin" "${args[@]}" >&2 </dev/null || rc=$?
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 1 ]; then
    rm -rf "$tmp"
    _skillspector_fail "scansione fallita (rc $rc)"
    return
  fi
  if [ "$format" = json ]; then
    cp "$tmp/summary.json" "$report" 2>/dev/null || { rm -rf "$tmp"; _skillspector_fail "report non prodotto"; return; }
  elif [ ! -f "$report" ]; then
    rm -rf "$tmp"
    _skillspector_fail "report non prodotto"
    return
  fi
  jq -c --arg i "$target" --arg f "$format" --arg r "$report" --argjson x "$rc" '
    {input:$i, format:$f, report:$r,
     score:(.risk_assessment.score | if type == "number" then floor else null end),
     severity:(.risk_assessment.severity | if type == "string" then . else null end),
     recommendation:(.risk_assessment.recommendation | if type == "string" then . else null end),
     findings:(.issues | if type == "array" then length else null end),
     exit:$x}' "$tmp/summary.json" 2>/dev/null ||
    jq -nc --arg i "$target" --arg f "$format" --arg r "$report" --argjson x "$rc" \
      '{input:$i,format:$f,report:$r,score:null,severity:null,recommendation:null,findings:null,exit:$x}'
  rm -rf "$tmp"
}
