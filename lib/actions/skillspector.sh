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
