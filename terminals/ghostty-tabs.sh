#!/usr/bin/env bash
# Otwiera okno Ghostty z 6 zakładkami zmigrowanymi z Wave (katalogi, tytuły z kolorowymi znacznikami i tła OSC 11).
set -euo pipefail

osascript <<'APPLESCRIPT'
tell application "Ghostty"
    activate

    -- 1. Mikrus-root (czerwony)
    set cfg1 to new surface configuration
    set initial working directory of cfg1 to "/Users/wojcio"
    set environment variables of cfg1 to {"GHOSTTY_TAB_BG=#221113"}
    set win to new window with configuration cfg1
    set name override of (selected tab of win) to "🔴 Mikrus-root"

    -- 2. Mikrua-wojcio (zielony)
    set cfg2 to new surface configuration
    set initial working directory of cfg2 to "/Users/wojcio"
    set environment variables of cfg2 to {"GHOSTTY_TAB_BG=#101f15"}
    set t2 to new tab in win with configuration cfg2
    set name override of t2 to "🟢 Mikrua-wojcio"

    -- 3. Omlx_local_AI (aqua-horizon / niebieski)
    set cfg3 to new surface configuration
    set initial working directory of cfg3 to "/Users/wojcio/Desktop/Devel/omlx_hermes_config"
    set environment variables of cfg3 to {"GHOSTTY_TAB_BG=#0f1d28"}
    set t3 to new tab in win with configuration cfg3
    set name override of t3 to "🔵 Omlx_local_AI"

    -- 4. ComfyUI (zielony)
    set cfg4 to new surface configuration
    set initial working directory of cfg4 to "/Users/wojcio"
    set environment variables of cfg4 to {"GHOSTTY_TAB_BG=#112119"}
    set t4 to new tab in win with configuration cfg4
    set name override of t4 to "🟢 ComfyUI"

    -- 5. Opencode (ciemny grafit)
    set cfg5 to new surface configuration
    set initial working directory of cfg5 to "/Users/wojcio/Desktop/Devel/ocr3_test"
    set environment variables of cfg5 to {"GHOSTTY_TAB_BG=#16181d"}
    set t5 to new tab in win with configuration cfg5
    set name override of t5 to "⚪ Opencode"

    -- 6. Hermes (ciepły bursztyn)
    set cfg6 to new surface configuration
    set initial working directory of cfg6 to "/Users/wojcio"
    set environment variables of cfg6 to {"GHOSTTY_TAB_BG=#1c1812"}
    set t6 to new tab in win with configuration cfg6
    set name override of t6 to "🟡 Hermes"

    -- Aktywuj zakładkę Omlx_local_AI (jak w Wave)
    select tab t3
end tell
APPLESCRIPT
