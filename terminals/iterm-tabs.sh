#!/usr/bin/env bash
# Otwiera okno iTerm2 z 6 kolorowymi zakładkami zmigrowanymi z Wave (Dynamic Profiles).
set -euo pipefail

osascript <<'APPLESCRIPT'
tell application "iTerm"
    activate
    set newWin to (create window with profile "Mikrus-root")
    tell newWin
        set t2 to (create tab with profile "Mikrus-wojcio")
        set t3 to (create tab with profile "Omlx_local_AI")
        set t4 to (create tab with profile "ComfyUI")
        set t5 to (create tab with profile "Opencode")
        set t6 to (create tab with profile "Hermes")
        select t3
    end tell
end tell
APPLESCRIPT
