#!/usr/bin/env bash
# Otwiera okno iTerm2 z 6 kolorowymi zakładkami (Dynamic Profiles)
# oraz domyślnym autostartem: Omlx_local_AI -> 'agy -c', Opencode -> 'opencode', Hermes -> 'hermes'.
# Użycie: itabs [--autostart|--no-autostart]
set -euo pipefail

AUTOSTART=1
case "${1:-}" in
  --no-autostart) AUTOSTART=0 ;;
  --autostart|"") AUTOSTART=1 ;;
  -h|--help)
    echo "Użycie: itabs [--autostart|--no-autostart]"
    exit 0
    ;;
  *)
    echo "Nieznana opcja: $1 (użyj --autostart, --no-autostart lub --help)" >&2
    exit 1
    ;;
esac

osascript - "$AUTOSTART" <<'APPLESCRIPT'
on run argv
    set doAutostart to (item 1 of argv) is "1"

    tell application "iTerm"
        activate
        set newWin to (create window with profile "Mikrus-root")
        tell newWin
            set t2 to (create tab with profile "Mikrus-wojcio")
            set t3 to (create tab with profile "Omlx_local_AI")
            set t4 to (create tab with profile "ComfyUI")
            set t5 to (create tab with profile "Opencode")
            set t6 to (create tab with profile "Hermes")
            if doAutostart then
                tell current session of t3 to write text "agy -c"
                tell current session of t5 to write text "opencode"
                tell current session of t6 to write text "hermes"
            end if
            select t3
        end tell
    end tell
end run
APPLESCRIPT
