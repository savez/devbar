#!/usr/bin/env bash
# devbar: apre un comando in un terminale (config .terminal).

# open_in_terminal <cmd> [args...]: ogni parola è quotata con printf %q.
open_in_terminal() {
  local cmd term esc
  term="$(config_get .terminal)"
  # iTerm e Ghostty lanciano il comando come processo della finestra, con l'ambiente di devbar
  # (avviato da launchd, PATH minimo): senza shell di login `brew` e gli altri non si trovano.
  case "$term" in
    iTerm | iTerm2 | Ghostty)
      set -- "${SHELL:-/bin/zsh}" -lc 'export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"; exec "$@"' _ "$@" ;;
  esac
  cmd="$(printf '%q ' "$@")"
  cmd="${cmd% }"
  # escape per una stringa AppleScript tra doppi apici
  esc="${cmd//\\/\\\\}"
  esc="${esc//\"/\\\"}"
  case "$term" in
    iTerm | iTerm2)
      osascript -e 'tell application "iTerm" to activate' \
        -e "tell application \"iTerm\" to create window with default profile command \"$esc\"" ;;
    Ghostty)
      osascript -e 'tell application "Ghostty" to activate' \
        -e "tell application \"Ghostty\" to new window with configuration {command:\"$esc\"}" ;;
    *)
      osascript -e 'tell application "Terminal" to activate' \
        -e "tell application \"Terminal\" to do script \"$esc\"" ;;
  esac
}

# action_tokensave_monitor: `tokensave monitor` (TUI live, globale) nel terminale.
action_tokensave_monitor() {
  command -v tokensave >/dev/null 2>&1 || { echo "tokensave non è installato" >&2; return 2; }
  open_in_terminal tokensave monitor
}

# action_open_terminal <path>: apre il terminale nella cartella (deve esistere).
action_open_terminal() {
  [ -n "${1:-}" ] && [ -d "$1" ] || { echo "uso: devbar run open-terminal <cartella esistente>" >&2; return 2; }
  # iTerm e Ghostty: il comando È il processo della finestra, `cd` da solo uscirebbe
  # subito e la finestra si chiuderebbe: dopo il cd si resta in una shell di login.
  case "$(config_get .terminal)" in
    iTerm | iTerm2 | Ghostty)
      open_in_terminal sh -c "cd $(printf '%q' "$1") && exec \"\${SHELL:-/bin/zsh}\" -l" ;;
    *) open_in_terminal cd "$1" ;;
  esac
}
