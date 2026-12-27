#!/usr/bin/env bash
# devbar: check devbar (nuova release di devbar stesso su GitHub).

DEVBAR_RELEASE_API="https://api.github.com/repos/savez/devbar/releases/latest"

# _devbar_plist_version <Info.plist>: versione x.y.z di un bundle.
_devbar_plist_version() {
  local v
  v="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$1" 2>/dev/null)" || return 1
  [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  echo "$v"
}

# _devbar_installed: versione del bundle che contiene questo motore. rc 1 dal repo e per le build
# locali (0.0.N): non vanno mai sostituite con una release.
_devbar_installed() {
  local v
  v="$(_devbar_plist_version "${DEVBAR_INFO_PLIST:-$DEVBAR_ROOT/../../Info.plist}")" || return 1
  case "$v" in 0.0.*) return 1 ;; esac
  echo "$v"
}

# _devbar_fetch_release: {"latest","sha256"} dell'ultima release. rc 1 anche se lo zip non c'è
# ancora: la release nasce qualche minuto prima della build.
_devbar_fetch_release() {
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 30 "$DEVBAR_RELEASE_API" 2>/dev/null |
    jq -ce '(.tag_name | strings | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) | ltrimstr("v")) as $v
      | [.assets[]? | select(.name == "devbar-\($v).zip") | .digest | strings
         | select(test("^sha256:[0-9a-f]{64}$")) | ltrimstr("sha256:")][0] | strings
      | {latest: $v, sha256: .}' 2>/dev/null
}

# _devbar_newer <a> <b>: rc 0 se b è più recente di a.
_devbar_newer() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$2" ]
}

# check_devbar [--force]: l'app controlla ogni ora, quindi la cache dura poco meno.
check_devbar() {
  local installed release latest extra
  installed="$(_devbar_installed)" || emit unconfigured 0 "devbar non installato da una release"
  if [ "${1:-}" = "--force" ] || ! cache_fresh devbar-release 50; then
    if release="$(_devbar_fetch_release)"; then
      cache_write devbar-release <<<"$release"
    elif [ -f "$(devbar_cache_dir)/devbar-release.json" ]; then
      echo "devbar: release di devbar non raggiungibili, uso la cache" >&2
    else
      emit error 0 "release di devbar non raggiungibili"
    fi
  fi
  latest="$(cache_read devbar-release | jq -er '.latest | strings')" || emit error 0 "cache delle release non valida"
  extra="$(jq -nc --arg i "$installed" --arg l "$latest" '{installed:$i,latest:$l}')"
  if _devbar_newer "$installed" "$latest"; then
    emit action 1 "devbar: nuova versione $latest" "[]" "$extra"
  fi
  emit ok 0 "devbar aggiornato" "[]" "$extra"
}
