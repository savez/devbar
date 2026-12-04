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
