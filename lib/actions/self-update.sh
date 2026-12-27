#!/usr/bin/env bash
# devbar: aggiornamento di devbar stesso dall'ultima release.

DEVBAR_RELEASE_DOWNLOAD="https://github.com/savez/devbar/releases/download"

# _self_update_fail <messaggio> [cartella temporanea da togliere]
_self_update_fail() {
  [ -z "${2:-}" ] || rm -rf "$2"
  jq -nc --arg e "$1" '{error:$e}'
}

# action_self_update [--yes]: scarica lo zip, ne verifica lo SHA-256 pubblicato da GitHub e la
# versione, poi lancia il suo install.sh staccato da qui. Finché non è tutto verificato l'app
# installata non si tocca.
action_self_update() {
  local installed release latest sha url tmp got log
  installed="$(_devbar_installed)" || { _self_update_fail "devbar non è installato da una release"; return 2; }
  release="$(_devbar_fetch_release)" || { _self_update_fail "release di devbar non raggiungibili"; return 2; }
  latest="$(jq -r .latest <<<"$release")"
  sha="$(jq -r .sha256 <<<"$release")"
  url="$DEVBAR_RELEASE_DOWNLOAD/v$latest/devbar-$latest.zip"
  _devbar_newer "$installed" "$latest" || { _self_update_fail "devbar è già aggiornato ($installed)"; return 2; }
  if [ "${1:-}" != "--yes" ]; then
    jq -nc --arg u "$url" --arg s "$sha" \
      '{tool:"devbar",plan:true,commands:["scarica \($u)","verifica SHA-256 \($s)","install.sh (chiude e riapre devbar)"]}'
    return 0
  fi

  tmp="$(mktemp -d "${TMPDIR:-/tmp}/devbar-update.XXXXXX")" || { _self_update_fail "cartella temporanea non creata"; return 2; }
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 300 -o "$tmp/devbar.zip" "$url" >&2 ||
    { _self_update_fail "download fallito" "$tmp"; return 2; }
  got="$(shasum -a 256 "$tmp/devbar.zip" | awk '{print $1}')"
  [ "$got" = "$sha" ] || { _self_update_fail "SHA-256 dello zip diverso da quello pubblicato" "$tmp"; return 2; }
  unzip -q "$tmp/devbar.zip" -d "$tmp/pkg" >&2 || { _self_update_fail "zip non valido" "$tmp"; return 2; }
  if [ "$(_devbar_plist_version "$tmp/pkg/devbar.app/Contents/Info.plist")" != "$latest" ] || [ ! -f "$tmp/pkg/install.sh" ]; then
    _self_update_fail "contenuto dello zip inatteso" "$tmp"
    return 2
  fi

  log="$(devbar_cache_dir)/self-update.log"
  mkdir -p "$(devbar_cache_dir)"
  # Gruppo di processi a sé (set -m): install.sh chiude l'app, e launchd con lei il suo gruppo.
  (
    set -m
    _self_update_install "$tmp" >"$log" 2>&1 </dev/null &
  )
  jq -nc --arg v "$latest" '{tool:"devbar",version:$v,started:true}'
}

# _self_update_install <cartella>: install.sh dello zip; se fallisce rimette e riapre l'app di prima.
_self_update_install() {
  local app="$HOME/Applications/devbar.app"
  sleep "${DEVBAR_UPDATE_DELAY:-2}" # l'app deve ricevere la risposta prima di essere chiusa
  if ! bash "$1/pkg/install.sh" install; then
    echo "devbar: installazione fallita, ripristino la versione precedente"
    if [ ! -d "$app" ] && [ -d "$app.old" ]; then mv "$app.old" "$app"; fi
    "${LAUNCHCTL:-/bin/launchctl}" bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/it.savez.devbar.plist" ||
      open "$app" || true
  fi
  rm -rf "$1"
}
