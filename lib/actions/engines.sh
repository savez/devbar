#!/usr/bin/env bash
# devbar: motori di inferenza locali (Strata e oMLX): stato, installazione, rimozione di
# motore e modelli. Le due rimozioni sono separate: togliere il motore non tocca i modelli.

ENGINE_IDS="strata omlx"
ENGINE_STRATA_INSTALLER="https://github.com/Niko1221/Strata/releases/latest/download/install.sh"
ENGINE_STRATA_DEFAULT_URL="http://127.0.0.1:8080"
ENGINE_OMLX_FORMULA="jundot/omlx/omlx"
ENGINE_OMLX_TAP="jundot/omlx"
ENGINE_OMLX_TAP_URL="https://github.com/jundot/omlx"

_engine_error() { jq -nc --arg e "$1" '{error:$e}'; }

_engine_valid() { case " $ENGINE_IDS " in *" $1 "*) [ -n "$1" ] ;; *) return 1 ;; esac; }

_engine_name() { case "$1" in strata) echo Strata ;; omlx) echo oMLX ;; esac; }

# _engine_strata_root: cartella dati di Strata, dal link messo dall'installer se è dentro la
# HOME, altrimenti quella predefinita.
_engine_strata_root() {
  local t
  t="$(readlink "$HOME/.local/bin/strata" 2>/dev/null)" || t=""
  case "$t" in
    *..*) ;;
    "$HOME"/*/strata/terminal/current/bin/strata) echo "${t%/terminal/current/bin/strata}"; return ;;
  esac
  echo "$HOME/.local/share/strata"
}

# _engine_bin <id>: percorso del comando, rc 1 se non installato.
_engine_bin() {
  local b
  case "$1" in
    strata)
      b="$(_engine_strata_root)/terminal/current/bin/strata"
      [ -x "$b" ] && echo "$b"
      ;;
    omlx) command -v omlx 2>/dev/null ;;
  esac
}

# _engine_removable <id>: rc 0 se devbar sa togliere il motore (oMLX: solo la formula Homebrew,
# non l'app da DMG o cask).
_engine_removable() {
  local b
  b="$(_engine_bin "$1")" || return 1
  [ "$1" = omlx ] || return 0
  case "$(devbar_resolve_link "$b")" in */Cellar/omlx/*) return 0 ;; esac
  return 1
}

# _engine_get <url>: corpo della risposta, anche con stato HTTP di errore (oMLX: 503 in avvio).
_engine_get() { curl -sS --noproxy '*' --max-time 2 "$1" 2>/dev/null; }

_engine_state_json() { # <stato> <dettaglio> <dashboard>
  jq -nc --arg s "$1" --arg d "$2" --arg u "$3" \
    '{state:$s,detail:(if $d == "" then null else $d end),dashboard:(if $u == "" then null else $u end)}'
}

# _engine_strata_state: `strata launch --status` conosce avvio e indirizzo; un server lanciato in
# altro modo (strata serve, app desktop) si trova sulla porta predefinita.
_engine_strata_state() {
  local bin raw="" row="" state=stopped url="$ENGINE_STRATA_DEFAULT_URL" health model="" code
  if bin="$(_engine_bin strata)"; then
    raw="$("$bin" launch --status --output json 2>/dev/null)" || raw=""
    row="$(jq -c '[.running[]? | select(.state == "ready" or .state == "starting")] | sort_by(.state)[0] // empty' <<<"$raw" 2>/dev/null)" || row=""
  fi
  if [ -n "$row" ]; then
    state="$(jq -r .state <<<"$row")"
    url="$(jq -r '.url // empty' <<<"$row")"
    url="${url%/}"
    [ -n "$url" ] || url="$ENGINE_STRATA_DEFAULT_URL"
  fi
  if [ "$state" = starting ]; then _engine_state_json starting "" ""; return; fi
  health="$(_engine_get "$url/health")" || health=""
  if jq -e '.service == "strata"' <<<"$health" >/dev/null 2>&1; then
    state=ready
    model="$(jq -r '.model // empty | tostring' <<<"$health")"
  fi
  if [ "$state" = stopped ]; then _engine_state_json stopped "" ""; return; fi
  # /api-monitor (token/s, richieste) può essere spento: allora la pagina principale
  code="$(curl -sS --noproxy '*' --max-time 2 -o /dev/null -w '%{http_code}' "$url/api-monitor" 2>/dev/null)" || code=""
  if [ "$code" = 200 ]; then url="$url/api-monitor"; else url="$url/"; fi
  _engine_state_json ready "$model" "$url"
}

# _engine_omlx_state: /health è senza chiave; "loading" (503) finché precarica i modelli.
_engine_omlx_state() {
  local cfg="$HOME/.omlx/settings.json" host="" port="" health st n detail=""
  if [ -f "$cfg" ]; then
    host="$(jq -r '.server.host // empty' "$cfg" 2>/dev/null)" || host=""
    port="$(jq -r '.server.port // empty' "$cfg" 2>/dev/null)" || port=""
  fi
  [[ "$host" =~ ^[0-9]+(\.[0-9]+){3}$ ]] && [ "$host" != 0.0.0.0 ] || host=127.0.0.1
  [[ "$port" =~ ^[0-9]+$ ]] || port=8000
  health="$(_engine_get "http://$host:$port/health")" || health=""
  st="$(jq -r 'if type == "object" and has("engine_pool") then .status else empty end' <<<"$health" 2>/dev/null)" || st=""
  case "$st" in
    healthy)
      n="$(jq -r '.engine_pool.loaded_count // 0' <<<"$health")"
      if [ "$n" = 1 ]; then detail="1 modello in memoria"; else detail="$n modelli in memoria"; fi
      _engine_state_json ready "$detail" "http://$host:$port/admin/dashboard"
      ;;
    loading) _engine_state_json starting "" "" ;;
    *) _engine_state_json stopped "" "" ;;
  esac
}

_engine_state() { "_engine_$1_state"; }

# _engine_model_dirs <id>: cartelle di modelli del motore nelle posizioni predefinite, le sole che
# devbar cancella. Un link verso altrove non si tocca.
_engine_model_dirs() {
  local root d
  case "$1" in
    strata) root="$(_engine_strata_root)/Strata-data"; set -- models packs ;;
    omlx) root="$HOME/.omlx"; set -- models gguf ;;
  esac
  [ ! -L "$root" ] || return 0
  for d in "$@"; do
    d="$root/$d"
    if [ -d "$d" ] && [ ! -L "$d" ] && [ -n "$(ls -A "$d" 2>/dev/null)" ]; then echo "$d"; fi
  done
}

# _engine_external_dirs <id>: cartelle di modelli scelte dall'utente fuori da quelle predefinite.
_engine_external_dirs() {
  local def cfg filter
  case "$1" in
    strata)
      def="$(_engine_strata_root)/Strata-data" cfg="$HOME/.config/strata/settings.json"
      filter='.data_dir // empty'
      ;;
    omlx)
      def="$HOME/.omlx/models" cfg="$HOME/.omlx/settings.json"
      filter='[.model.model_dirs[]?, .model.model_dir // empty] | unique[]'
      ;;
  esac
  [ -f "$cfg" ] || return 0
  jq -r --arg d "$def" "$filter | strings | rtrimstr(\"/\") | select(. != \"\" and . != \$d)" "$cfg" 2>/dev/null || true
}

_engine_lines_json() { jq -Rnc '[inputs | select(length > 0)]'; }

# _engine_bytes: byte occupati dalle cartelle su stdin.
_engine_bytes() {
  local d k tot=0
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    k="$(du -sk "$d" 2>/dev/null | awk '{print $1}')" || k=0
    tot=$((tot + ${k:-0} * 1024))
  done
  echo "$tot"
}

# action_engines_status: {engines:[{id,name,installed,removable,state,detail,dashboard,
# models:{paths,bytes,external}}]}, rc 0. Sola lettura: non avvia nulla.
action_engines_status() {
  local id inst rem dirs all='[]'
  for id in $ENGINE_IDS; do
    inst=false rem=false
    if _engine_bin "$id" >/dev/null; then inst=true; fi
    if _engine_removable "$id"; then rem=true; fi
    dirs="$(_engine_model_dirs "$id")"
    all="$(jq -c --arg id "$id" --arg n "$(_engine_name "$id")" --argjson i "$inst" --argjson r "$rem" \
      --argjson s "$(_engine_state "$id")" --argjson p "$(_engine_lines_json <<<"$dirs")" \
      --argjson b "$(_engine_bytes <<<"$dirs")" --argjson x "$(_engine_external_dirs "$id" | _engine_lines_json)" \
      '. + [{id:$id,name:$n,installed:$i,removable:$r} + $s + {models:{paths:$p,bytes:$b,external:$x}}]' <<<"$all")"
  done
  jq -nc --argjson e "$all" '{engines:$e}'
}

# _engine_flow <verbo> <id> <piano> <funzione> [--yes [--here]]: senza --yes il piano (una riga per
# comando, su stdin di jq); --yes apre il terminale, che rilancia con --here ed esegue.
_engine_flow() {
  local verb="$1" id="$2" plan="$3" fn="$4" yes=false here=false a rc=0
  shift 4
  for a in "$@"; do
    case "$a" in --yes) yes=true ;; --here) here=true ;; esac
  done
  if [ "$yes" = false ]; then
    jq -nc --arg t "$id" --argjson c "$(_engine_lines_json <<<"$plan")" '{tool:$t,plan:true,commands:$c}'
    return 0
  fi
  if [ "$here" = false ]; then
    open_in_terminal "$DEVBAR_ROOT/bin/devbar" run "$verb" "$id" --yes --here >/dev/null ||
      { _engine_error "apertura del terminale fallita"; return 2; }
    jq -nc --arg t "$id" '{tool:$t,terminal:true}'
    return 0
  fi
  "$fn" "$id" >&2 || rc=$?
  [ "$rc" -eq 0 ] || { _engine_error "$verb $id: fallito (rc $rc)"; return 2; }
  jq -nc --arg t "$id" '{tool:$t,done:true}'
}

# action_engine_install <strata|omlx> [--yes [--here]]
action_engine_install() {
  local id="${1:-}" plan
  _engine_valid "$id" || { _engine_error "motore sconosciuto: $id"; return 2; }
  shift
  if [ "$id" = strata ]; then
    plan="curl -fsSL $ENGINE_STRATA_INSTALLER -o install.sh
sh install.sh"
  else
    command -v brew >/dev/null 2>&1 || { _engine_error "serve Homebrew per installare oMLX"; return 2; }
    plan="brew tap $ENGINE_OMLX_TAP $ENGINE_OMLX_TAP_URL
brew install --formula $ENGINE_OMLX_FORMULA"
  fi
  _engine_flow engine-install "$id" "$plan" _engine_do_install "$@"
}

_engine_do_install() {
  local tmp rc=0
  if [ "$1" = omlx ]; then
    # "omlx" da solo indicherebbe il cask omonimo: sempre il nome completo della formula
    brew tap "$ENGINE_OMLX_TAP" "$ENGINE_OMLX_TAP_URL" || return
    brew install --formula "$ENGINE_OMLX_FORMULA"
    return
  fi
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/devbar-strata.XXXXXX")" || return
  # l'installer verifica da sé checksum e firma del pacchetto
  if curl -fsSL --connect-timeout 15 --max-time 120 "$ENGINE_STRATA_INSTALLER" -o "$tmp/install.sh"; then
    sh "$tmp/install.sh" || rc=$?
  else
    rc=$?
  fi
  rm -rf "$tmp"
  return "$rc"
}

# action_engine_start <strata|omlx>: avvia il motore in background (diretto, come colima-start).
action_engine_start() {
  local id="${1:-}" bin
  _engine_valid "$id" || { _engine_error "motore sconosciuto: $id"; return 2; }
  bin="$(_engine_bin "$id")" || { _engine_error "$(_engine_name "$id") non installato"; return 2; }
  "_engine_start_$id" "$bin"
}

# _engine_start_strata <bin>: riparte l'ultimo preset usato. Senza preset, o se mancano file da
# scaricare (decine di GB), si apre la procedura guidata nel terminale: sceglie l'utente.
_engine_start_strata() {
  local bin="$1" preset plan out rc=0 msg
  preset="$("$bin" launch --list-presets --output json 2>/dev/null </dev/null |
    jq -r '[.presets[]?] | sort_by(.last_used // "") | last | .name // empty' 2>/dev/null)" || preset=""
  if [ -n "$preset" ]; then
    plan="$("$bin" launch --preset "$preset" --plan --output json 2>/dev/null </dev/null)" || plan=""
  fi
  if [ -z "$preset" ] || ! jq -e '.plan.download | .gb == 0 and (.engine_missing | not)' <<<"$plan" >/dev/null 2>&1; then
    open_in_terminal "$bin" launch >/dev/null || { _engine_error "apertura del terminale fallita"; return 2; }
    jq -nc '{tool:"strata",terminal:true}'
    return 0
  fi
  # Su file, non in una pipe: il server che resta acceso non deve tenere aperto il nostro output.
  out="$(mktemp "${TMPDIR:-/tmp}/devbar-strata.XXXXXX")" || return 2
  "$bin" launch --preset "$preset" --yes --no-tui --output json >"$out" 2>/dev/null </dev/null || rc=$?
  msg="$(jq -rs 'last | if type != "object" then empty elif .ok == false then .error.message elif .serving == false then .message else empty end // empty' "$out" 2>/dev/null)" || msg=""
  rm -f "$out"
  if [ "$rc" -ne 0 ] || [ -n "$msg" ]; then
    _engine_error "${msg:-avvio di Strata fallito (rc $rc)}"
    return 2
  fi
  jq -nc '{tool:"strata",done:true}'
}

# _engine_start_omlx <bin>: con Homebrew `services run`, non `start` (né `omlx start`, che lo
# chiama): start lo registrerebbe anche all'avvio del Mac.
_engine_start_omlx() {
  local i=0 rc=0
  if _engine_removable omlx; then
    brew services run "$ENGINE_OMLX_FORMULA" >&2 || rc=$?
  else
    "$1" start >&2 || rc=$?
  fi
  [ "$rc" -eq 0 ] || { _engine_error "avvio di oMLX fallito (rc $rc)"; return 2; }
  # il servizio parte subito, il server risponde dopo qualche secondo
  while [ "$(_engine_state omlx | jq -r .state)" = stopped ]; do
    i=$((i + 1))
    [ "$i" -le "${DEVBAR_ENGINE_WAIT:-60}" ] || { _engine_error "oMLX avviato ma non risponde: vedi ~/.omlx/logs/server.log"; return 2; }
    sleep 1
  done
  jq -nc '{tool:"omlx",done:true}'
}

# action_engine_stop <strata|omlx>: ferma il motore.
action_engine_stop() {
  local id="${1:-}" bin
  _engine_valid "$id" || { _engine_error "motore sconosciuto: $id"; return 2; }
  bin="$(_engine_bin "$id")" || { _engine_error "$(_engine_name "$id") non installato"; return 2; }
  _engine_stop "$id" "$bin" >&2
  _engine_require_stopped "$id" 2>/dev/null ||
    { _engine_error "$(_engine_name "$id") è ancora in esecuzione: forse è stato avviato in altro modo"; return 2; }
  jq -nc --arg t "$id" '{tool:$t,done:true}'
}

# _engine_stop <id> <bin>: l'esito lo dice lo stato, non l'rc.
_engine_stop() {
  if [ "$1" = strata ]; then
    "$2" launch --stop || true
  elif _engine_removable omlx; then
    brew services stop "$ENGINE_OMLX_FORMULA" || true
  else
    "$2" stop || true
  fi
}

# action_engine_remove <strata|omlx> [--yes [--here]]: ferma e toglie il motore; modelli e
# impostazioni restano.
action_engine_remove() {
  local id="${1:-}" plan root
  _engine_valid "$id" || { _engine_error "motore sconosciuto: $id"; return 2; }
  shift
  _engine_removable "$id" || { _engine_error "$(_engine_name "$id") non è installato da qui: devbar non può rimuoverlo"; return 2; }
  if [ "$id" = strata ]; then
    root="$(_engine_strata_root)"
    plan="strata launch --stop
rm -rf $root/terminal
rm -rf $root/components
rm $HOME/.local/bin/strata"
  else
    plan="brew services stop $ENGINE_OMLX_FORMULA
brew uninstall --formula $ENGINE_OMLX_FORMULA"
  fi
  _engine_flow engine-remove "$id" "$plan
I modelli scaricati restano sul disco." _engine_do_remove "$@"
}

_engine_do_remove() {
  local bin root link="$HOME/.local/bin/strata"
  bin="$(_engine_bin "$1")" || return
  _engine_stop "$1" "$bin"
  _engine_require_stopped "$1" || return
  if [ "$1" = omlx ]; then
    brew uninstall --formula "$ENGINE_OMLX_FORMULA"
    return
  fi
  root="$(_engine_strata_root)"
  # il link si toglie solo se è quello dell'installer di Strata
  case "$(readlink "$link" 2>/dev/null || true)" in
    "$root/terminal/current/bin/strata") rm -f "$link" || return ;;
  esac
  rm -rf "$root/terminal" "$root/components"
}

_engine_require_stopped() {
  [ "$(_engine_state "$1" | jq -r .state)" = stopped ] && return 0
  echo "devbar: $(_engine_name "$1") è ancora in esecuzione: fermalo e riprova" >&2
  return 1
}

# action_engine_models_remove <strata|omlx> [--yes [--here]]: cancella i modelli nelle cartelle
# predefinite. Definitivo: non passa dal registro delle modifiche.
action_engine_models_remove() {
  local id="${1:-}" dirs plan d
  _engine_valid "$id" || { _engine_error "motore sconosciuto: $id"; return 2; }
  shift
  dirs="$(_engine_model_dirs "$id")"
  [ -n "$dirs" ] || { _engine_error "nessun modello da rimuovere"; return 2; }
  _engine_require_stopped "$id" 2>/dev/null ||
    { _engine_error "$(_engine_name "$id") è in esecuzione: fermalo prima di rimuovere i modelli"; return 2; }
  plan="$(while IFS= read -r d; do printf 'rm -rf %s\n' "$d"; done <<<"$dirs")
Cancellazione definitiva: non si può annullare."
  _engine_flow engine-models-remove "$id" "$plan" _engine_do_models_remove "$@"
}

_engine_do_models_remove() {
  local d
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    echo "rimuovo $d"
    rm -rf "$d" || return
    mkdir -p "$d" || return
  done <<<"$(_engine_model_dirs "$1")"
}
