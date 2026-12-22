#!/usr/bin/env bash
# Otwiera okno Ghostty z 6 zakładkami (katalogi, tytuły z kolorowymi znacznikami, tła OSC 11)
# oraz domyślnym autostartem: Omlx_local_AI -> 'agy -c', Opencode -> 'opencode', Hermes -> 'hermes'.
# Użycie: gtabs [--autostart|--no-autostart]
set -euo pipefail

AUTOSTART=1
case "${1:-}" in
  --no-autostart) AUTOSTART=0 ;;
  --autostart|"") AUTOSTART=1 ;;
  -h|--help)
    cat <<'EOF'
Użycie: gtabs [--autostart|--no-autostart]

Otwiera okno Ghostty z 6 zakładkami roboczymi:
  1) 🔴 Mikrus-root      (~)
  2) 🟢 Mikrus-wojcio    (~)
  3) 🔵 Omlx_local_AI    (~/Desktop/Devel/omlx_hermes_config)  [autostart: agy -c]
  4) 🟢 ComfyUI          (~)
  5) ⚪ Opencode         (~/Desktop/Devel/ocr3_test)           [autostart: opencode]
  6) 🟡 Hermes           (~)                                   [autostart: hermes]

Opcje:
  --autostart      (domyślnie) uruchamia agy -c / opencode / hermes w odpowiednich zakładkach
  --no-autostart   otwiera same czyste powłoki zsh bez uruchamiania narzędzi
EOF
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

    tell application "Ghostty"
        activate

        -- 1. Mikrus-root (czerwony)
        set cfg1 to new surface configuration
        set initial working directory of cfg1 to "/Users/wojcio"
        set environment variables of cfg1 to {"GHOSTTY_TAB_BG=#221113", "GHOSTTY_NO_AUTOSTART=1"}
        set win to new window with configuration cfg1
        set name override of (selected tab of win) to "🔴 Mikrus-root"

        -- 2. Mikrus-wojcio (zielony)
        set cfg2 to new surface configuration
        set initial working directory of cfg2 to "/Users/wojcio"
        set environment variables of cfg2 to {"GHOSTTY_TAB_BG=#101f15", "GHOSTTY_NO_AUTOSTART=1"}
        set t2 to new tab in win with configuration cfg2
        set name override of t2 to "🟢 Mikrus-wojcio"

        -- 3. Omlx_local_AI (aqua-horizon / niebieski) -> agy -c
        set cfg3 to new surface configuration
        set initial working directory of cfg3 to "/Users/wojcio/Desktop/Devel/omlx_hermes_config"
        if doAutostart then
            set environment variables of cfg3 to {"GHOSTTY_TAB_BG=#0f1d28", "GHOSTTY_AUTOSTART_CMD=agy -c"}
        else
            set environment variables of cfg3 to {"GHOSTTY_TAB_BG=#0f1d28", "GHOSTTY_NO_AUTOSTART=1"}
        end if
        set t3 to new tab in win with configuration cfg3
        set name override of t3 to "🔵 Omlx_local_AI"

        -- 4. ComfyUI (zielony)
        set cfg4 to new surface configuration
        set initial working directory of cfg4 to "/Users/wojcio"
        set environment variables of cfg4 to {"GHOSTTY_TAB_BG=#112119", "GHOSTTY_NO_AUTOSTART=1"}
        set t4 to new tab in win with configuration cfg4
        set name override of t4 to "🟢 ComfyUI"

        -- 5. Opencode (ciemny grafit) -> opencode
        set cfg5 to new surface configuration
        set initial working directory of cfg5 to "/Users/wojcio/Desktop/Devel/ocr3_test"
        if doAutostart then
            set environment variables of cfg5 to {"GHOSTTY_TAB_BG=#16181d", "GHOSTTY_AUTOSTART_CMD=opencode"}
        else
            set environment variables of cfg5 to {"GHOSTTY_TAB_BG=#16181d", "GHOSTTY_NO_AUTOSTART=1"}
        end if
        set t5 to new tab in win with configuration cfg5
        set name override of t5 to "⚪ Opencode"

        -- 6. Hermes (ciepły bursztyn) -> hermes
        set cfg6 to new surface configuration
        set initial working directory of cfg6 to "/Users/wojcio"
        if doAutostart then
            set environment variables of cfg6 to {"GHOSTTY_TAB_BG=#1c1812", "GHOSTTY_AUTOSTART_CMD=hermes"}
        else
            set environment variables of cfg6 to {"GHOSTTY_TAB_BG=#1c1812", "GHOSTTY_NO_AUTOSTART=1"}
        end if
        set t6 to new tab in win with configuration cfg6
        set name override of t6 to "🟡 Hermes"

        -- Aktywuj zakładkę Omlx_local_AI
        select tab t3
    end tell
end run
APPLESCRIPT
