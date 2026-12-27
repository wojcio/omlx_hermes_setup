#!/usr/bin/env bash
# ==============================================================================
# install.sh — Kompletny instalator nowego środowiska AI (Apple Silicon / macOS)
#
# UWAGA: Skrypt przeznaczony wyłącznie do instalacji i konfiguracji NOWEGO
# środowiska (świeży Mac lub przeniesienie na nowy dysk/maszynę).
#
# Instaluje i konfiguruje cały stack:
#   1. Splash (splash-m1 na M1/M2 lub incoai/tap/splash na M3/M4+)
#   2. SplashControl GUI (/Applications/Splash.app)    — na porcie 8001
#   3. oMLX (/Applications/oMLX.app)                   — na porcie 8000
#   4. Hermes Agent (~/.local/bin/hermes)              — provider omlx (:8000) + splash (:8001)
#   5. OpenCode CLI (~/.opencode/bin/opencode)         — provider omlx (:8000) + splash_loop (:8001)
#   6. Cherry Studio (/Applications/Cherry Studio.app) — provider oMLX (:8000) + Splash (:8001)
#   7. Ghostty (/Applications/Ghostty.app)             — natywny terminal Metal + 6 zakładek (gtabs)
#
# Następnie pyta o katalog modeli, proponuje TOP 5 najlepszych modeli
# odwzorowujących wszystkie 7 ról z projektu (HowTo_JakUzywac.md) i automatycznie
# konfiguruje oMLX, Splash/SplashControl, Hermesa, OpenCode, Cherry Studio oraz Ghostty.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Flagi i wartości domyślne ---
DEFAULT_MODELS_DIR="${HOME}/.lmstudio/models"
MODELS_DIR=""
SELECT_ARG=""
SKIP_APPS=0
SKIP_DOWNLOAD=0
SKIP_SPLASH_REGISTER=0
SKIP_CHERRY=0
SKIP_GHOSTTY=0
REINSTALL_APPS=0
DRY_RUN=0
NON_INTERACTIVE=0

OMLX_PORT=8000
SPLASH_PORT=8001

# --- Kolory ---
BOLD="\033[1m"
GREEN="\033[32m"
YELLOW="\033[33m"
RED="\033[31m"
CYAN="\033[36m"
DIM="\033[2m"
RESET="\033[0m"

log_step() { printf "\n${BOLD}${CYAN}==> %s${RESET}\n" "$*"; }
log_ok()   { printf "${GREEN}[OK]${RESET} %s\n" "$*"; }
log_warn() { printf "${YELLOW}[UWAGA]${RESET} %s\n" "$*"; }
log_err()  { printf "${RED}[BŁĄD]${RESET} %s\n" "$*" >&2; }

usage() {
  cat <<'EOF'
Użycie: ./install.sh [opcje]

Skrypt do stawiania nowego środowiska:
  Splash + SplashControl GUI (:8001) + oMLX (:8000) + Hermes Agent + OpenCode + Cherry Studio + Ghostty
  oraz automatycznej konfiguracji Top 5 modeli pokrywających wszystkie 7 ról projektu.

Opcje:
  --models-dir PATH        Ścieżka katalogu modeli (bez pytania interaktywnego)
  --select LIST            Wybór modeli z Top 5: "all", "none", lub lista np. "1,3,5"
  --skip-apps              Pomija instalację aplikacji (tylko modele + konfiguracja)
  --skip-download          Pomija pobieranie modeli z Hugging Face (konfiguruje obecne)
  --skip-splash-register   Pomija jednorazową rejestrację SHA-256 modeli w Splash GUI
  --skip-cherry            Pomija wstrzyknięcie providerów (CDP) do aplikacji Cherry Studio
  --skip-ghostty           Pomija instalację i konfigurację terminala Ghostty
  --reinstall              Wymusza ponowną instalację/aktualizację wszystkich 7 narzędzi
  --yes                    Tryb bez interakcji (używa domyślnych/podanych flag)
  --dry-run                Symulacja planu instalacji bez zapisywania zmian na dysku
  -h, --help               Wyświetla tę pomoc

Przykłady:
  ./install.sh                                      # pełny kreator interaktywny
  ./install.sh --dry-run                            # bezpieczny podgląd planu bez zmian
  ./install.sh --models-dir ~/.lmstudio/models --select "1,3,4,5" --yes
  ./install.sh --skip-apps --skip-download --models-dir /Volumes/SSD/models --yes
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --models-dir)           MODELS_DIR="$2"; shift 2 ;;
    --select)               SELECT_ARG="$2"; shift 2 ;;
    --skip-apps)            SKIP_APPS=1; shift ;;
    --skip-download)        SKIP_DOWNLOAD=1; shift ;;
    --skip-splash-register) SKIP_SPLASH_REGISTER=1; shift ;;
    --skip-cherry)          SKIP_CHERRY=1; shift ;;
    --skip-ghostty)         SKIP_GHOSTTY=1; shift ;;
    --reinstall)            REINSTALL_APPS=1; shift ;;
    --yes|-y)               NON_INTERACTIVE=1; shift ;;
    --dry-run)              DRY_RUN=1; shift ;;
    -h|--help)              usage; exit 0 ;;
    *)                      log_err "Nieznana opcja: $1"; usage; exit 1 ;;
  esac
done

# Upewnij się, że Homebrew i lokalne binarki są w PATH
if [[ -x "/opt/homebrew/bin/brew" ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi
export PATH="${HOME}/.local/bin:${HOME}/.opencode/bin:/opt/homebrew/bin:${PATH}"

run_or_dry() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] %s${RESET}\n" "$*"
    return 0
  fi
  "$@"
}

# ==============================================================================
# KROK 1: Audyt sprzętu (Apple Silicon, generacja M1/M2 vs M3+, RAM, SSD)
# ==============================================================================
log_step "1/6 Audyt sprzętu i środowiska macOS"

if [[ "$(uname -s)" != "Darwin" ]] || [[ "$(uname -m)" != "arm64" ]]; then
  log_err "Wymagany komputer Mac z Apple Silicon (macOS arm64). Wykryto: $(uname -s)/$(uname -m)"
  exit 1
fi

CPU_BRAND="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
MEM_BYTES="$(sysctl -n hw.memsize)"
MEM_GB=$(( MEM_BYTES / 1024 / 1024 / 1024 ))
MACOS_VER="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VER%%.*}"
FREE_GB="$(df -g "$HOME" | awk 'NR==2 {print $4}')"

# Detekcja M1/M2 (wymaga forka paperniuk/splash -> splash-m1) vs M3/M4+ (upstream incoai/tap/splash)
IS_M1_OR_M2=0
if echo "$CPU_BRAND" | grep -qE "Apple M1|Apple M2"; then
  IS_M1_OR_M2=1
fi

# Dobór bezpiecznego limitu pamięci oMLX i Splash pod wykryty RAM
if (( MEM_GB >= 180 )); then
  OMLX_MAX_MEM="186GB"
  SPLASH_MAX_MEM="80G"
elif (( MEM_GB >= 120 )); then
  OMLX_MAX_MEM="110GB"
  SPLASH_MAX_MEM="72G"
elif (( MEM_GB >= 90 )); then
  OMLX_MAX_MEM="80GB"
  SPLASH_MAX_MEM="56G"
elif (( MEM_GB >= 60 )); then
  OMLX_MAX_MEM="48GB"
  SPLASH_MAX_MEM="40G"
else
  OMLX_MAX_MEM="$(( MEM_GB * 70 / 100 ))GB"
  SPLASH_MAX_MEM="$(( MEM_GB * 60 / 100 ))G"
fi

log_ok "CPU: ${CPU_BRAND} | macOS ${MACOS_VER} | RAM: ${MEM_GB} GB | Wolne SSD: ${FREE_GB} GB"
log_ok "Budżet pamięci: oMLX=${OMLX_MAX_MEM} (port ${OMLX_PORT}) | Splash=${SPLASH_MAX_MEM} (port ${SPLASH_PORT})"
if [[ "$IS_M1_OR_M2" -eq 1 ]]; then
  log_ok "Wykryto M1/M2 → preferowany silnik Splash: paperniuk/splash (splash-m1)"
else
  log_ok "Wykryto M3/M4+ → preferowany silnik Splash: incoai/tap/splash (splash)"
fi
if [[ "$DRY_RUN" -eq 1 ]]; then
  log_warn "Tryb --dry-run aktywny: żadne pliki ani aplikacje nie zostaną zmodyfikowane."
fi

# ==============================================================================
# KROK 2: Instalacja 7 komponentów stacku (Homebrew, Splash, Splash GUI, oMLX, Hermes, OpenCode, Cherry Studio, Ghostty)
# ==============================================================================
log_step "2/6 Instalacja stacku (Splash, SplashControl GUI, oMLX, Hermes, OpenCode, Cherry Studio, Ghostty)"

install_homebrew() {
  if command -v brew >/dev/null 2>&1; then
    log_ok "Homebrew dostępny: $(brew --version | head -n1)"
    return 0
  fi
  log_warn "Brak Homebrew — instaluję Homebrew..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] Instalacja Homebrew${RESET}\n"
    return 0
  fi
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  if [[ -x "/opt/homebrew/bin/brew" ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
  log_ok "Homebrew zainstalowany."
}

install_splash_engine() {
  if [[ "$IS_M1_OR_M2" -eq 1 ]]; then
    if [[ -x "/opt/homebrew/bin/splash-m1" && "$REINSTALL_APPS" -eq 0 ]]; then
      log_ok "Splash M1 już zainstalowany: $(/opt/homebrew/bin/splash-m1 --version 2>/dev/null || echo '/opt/homebrew/bin/splash-m1')"
      SPLASH_BIN="/opt/homebrew/bin/splash-m1"
      return 0
    fi
    log_ok "Instaluję najnowszą wersję Splash M1 (paperniuk/splash)..."
    if [[ "$DRY_RUN" -eq 1 ]]; then
      printf "${DIM}[DRY-RUN] curl -fsSL https://api.github.com/repos/paperniuk/splash/releases/latest -> install-m1.sh | sh${RESET}\n"
      SPLASH_BIN="/opt/homebrew/bin/splash-m1"
      return 0
    fi
    local inst_url
    inst_url="$(python3 - <<'PY'
import json, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/paperniuk/splash/releases/latest",
    headers={"User-Agent": "omlx-hermes-installer", "Accept": "application/vnd.github+json"},
)
d = json.loads(urllib.request.urlopen(req, timeout=20).read().decode())
for a in d.get("assets", []):
    if a.get("name") == "install-m1.sh":
        print(a["browser_download_url"])
        break
PY
    )"
    if [[ -z "$inst_url" ]]; then
      log_err "Nie udało się znaleźć install-m1.sh w najnowszym wydaniu paperniuk/splash."
      return 1
    fi
    curl -fsSL "$inst_url" | SPLASH_M1_KEEP=2 sh
    SPLASH_BIN="/opt/homebrew/bin/splash-m1"
    # Na M1/M2 podlinkuj /opt/homebrew/bin/splash -> splash-m1, żeby GUI nigdy nie odpaliło binarki M3+
    ln -sfn "$SPLASH_BIN" /opt/homebrew/bin/splash 2>/dev/null || true
    log_ok "Zainstalowano: $($SPLASH_BIN --version 2>/dev/null || echo "$SPLASH_BIN")"
  else
    if command -v splash >/dev/null 2>&1 && [[ "$REINSTALL_APPS" -eq 0 ]]; then
      SPLASH_BIN="$(command -v splash)"
      log_ok "Splash już zainstalowany: $($SPLASH_BIN --version 2>/dev/null || echo "$SPLASH_BIN")"
      return 0
    fi
    log_ok "Instaluję Splash (incoai/tap/splash) przez Homebrew..."
    run_or_dry brew tap incoai/tap
    if [[ "$REINSTALL_APPS" -eq 1 ]]; then
      run_or_dry brew reinstall incoai/tap/splash
    else
      run_or_dry brew install incoai/tap/splash
    fi
    SPLASH_BIN="/opt/homebrew/bin/splash"
    log_ok "Splash zainstalowany (${SPLASH_BIN})."
  fi
}

install_splash_gui() {
  if [[ -d "/Applications/Splash.app" && "$REINSTALL_APPS" -eq 0 ]]; then
    local ver
    ver="$(defaults read /Applications/Splash.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo 'nieznana')"
    log_ok "SplashControl GUI już zainstalowane (/Applications/Splash.app, v${ver})."
    return 0
  fi
  log_ok "Pobieram najnowsze wydanie SplashControl GUI (vlewin/splash-control)..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] Pobranie SplashControl-*.zip z vlewin/splash-control -> /Applications/Splash.app${RESET}\n"
    return 0
  fi
  local tmp_dir zip_url zip_file found_app
  tmp_dir="$(mktemp -d)"
  zip_url="$(python3 - <<'PY'
import json, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/vlewin/splash-control/releases/latest",
    headers={"User-Agent": "omlx-hermes-installer", "Accept": "application/vnd.github+json"},
)
d = json.loads(urllib.request.urlopen(req, timeout=20).read().decode())
for a in d.get("assets", []):
    if a.get("name", "").endswith(".zip"):
        print(a["browser_download_url"])
        break
PY
  )"
  if [[ -z "$zip_url" ]]; then
    rm -rf "$tmp_dir"
    log_warn "Nie udało się pobrać URL SplashControl GUI z GitHub Releases."
    return 1
  fi
  zip_file="${tmp_dir}/SplashControl.zip"
  curl -fL --progress-bar "$zip_url" -o "$zip_file"
  ditto -xk "$zip_file" "${tmp_dir}/unpacked"
  found_app="$(find "${tmp_dir}/unpacked" -maxdepth 2 -name "*.app" | head -n1)"
  if [[ -n "$found_app" && -d "$found_app" ]]; then
    pkill -TERM -x "SplashControl" 2>/dev/null || true
    sleep 1
    rm -rf "/Applications/Splash.app"
    cp -R "$found_app" "/Applications/Splash.app"
    xattr -dr com.apple.quarantine "/Applications/Splash.app" 2>/dev/null || true
    log_ok "Zainstalowano /Applications/Splash.app"
  else
    log_warn "W archiwum SplashControl nie znaleziono pakietu .app."
  fi
  rm -rf "$tmp_dir"
}

install_omlx_app() {
  if [[ -d "/Applications/oMLX.app" && "$REINSTALL_APPS" -eq 0 ]]; then
    local ver
    ver="$(defaults read /Applications/oMLX.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo 'nieznana')"
    log_ok "oMLX.app już zainstalowane (/Applications/oMLX.app, v${ver})."
    return 0
  fi
  log_ok "Pobieram najnowsze wydanie oMLX.app (jundot/omlx, macOS ${MACOS_MAJOR})..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] Pobranie oMLX .dmg (jundot/omlx) -> /Applications/oMLX.app${RESET}\n"
    return 0
  fi
  local tmp_dir dmg_url dmg_file mount_point
  tmp_dir="$(mktemp -d)"
  dmg_url="$(python3 - "$MACOS_MAJOR" <<'PY'
import json, sys, urllib.request
macos_major = sys.argv[1]
req = urllib.request.Request(
    "https://api.github.com/repos/jundot/omlx/releases?per_page=15",
    headers={"User-Agent": "omlx-hermes-installer", "Accept": "application/vnd.github+json"},
)
try:
    releases = json.loads(urllib.request.urlopen(req, timeout=20).read().decode())
except Exception:
    sys.exit(0)
for rel in releases:
    if rel.get("draft"):
        continue
    assets = [a for a in rel.get("assets", []) if a.get("name", "").endswith(".dmg")]
    if not assets:
        continue
    for a in assets:
        if f"macos{macos_major}" in a["name"].lower():
            print(a["browser_download_url"])
            sys.exit(0)
    for a in assets:
        n = a["name"].lower()
        if "intel" not in n and "x86" not in n:
            print(a["browser_download_url"])
            sys.exit(0)
PY
  )"
  if [[ -n "$dmg_url" ]]; then
    dmg_file="${tmp_dir}/oMLX.dmg"
    mount_point="${tmp_dir}/mnt"
    mkdir -p "$mount_point"
    curl -fL --progress-bar "$dmg_url" -o "$dmg_file"
    hdiutil attach "$dmg_file" -nobrowse -quiet -mountpoint "$mount_point"
    if [[ -d "${mount_point}/oMLX.app" ]]; then
      pkill -x "oMLX" 2>/dev/null || true
      sleep 1
      rm -rf "/Applications/oMLX.app"
      cp -R "${mount_point}/oMLX.app" "/Applications/oMLX.app"
      xattr -dr com.apple.quarantine "/Applications/oMLX.app" 2>/dev/null || true
      hdiutil detach "$mount_point" -quiet || true
      rm -rf "$tmp_dir"
      log_ok "Zainstalowano /Applications/oMLX.app"
      return 0
    fi
    hdiutil detach "$mount_point" -quiet || true
  fi
  rm -rf "$tmp_dir"
  log_warn "Fallback: instaluję oMLX przez Homebrew..."
  brew tap jundot/omlx https://github.com/jundot/omlx
  brew install jundot/omlx/omlx
}

install_hermes() {
  if command -v hermes >/dev/null 2>&1 && [[ "$REINSTALL_APPS" -eq 0 ]]; then
    log_ok "Hermes Agent już zainstalowany: $(hermes --version 2>/dev/null | head -n1 || command -v hermes)"
    return 0
  fi
  log_ok "Instaluję Hermes Agent (NousResearch/hermes-agent)..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] curl -fsSL https://raw.githubusercontent.com/NousResearch/hermes-agent/main/scripts/install.sh | bash${RESET}\n"
    return 0
  fi
  curl -fsSL https://raw.githubusercontent.com/NousResearch/hermes-agent/main/scripts/install.sh | bash
  log_ok "Hermes Agent zainstalowany."
}

install_opencode() {
  if command -v opencode >/dev/null 2>&1 && [[ "$REINSTALL_APPS" -eq 0 ]]; then
    log_ok "OpenCode CLI już zainstalowany: $(opencode --version 2>/dev/null | head -n1 || command -v opencode)"
    return 0
  fi
  log_ok "Instaluję OpenCode CLI (https://opencode.ai/install)..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] curl -fsSL https://opencode.ai/install | bash${RESET}\n"
    return 0
  fi
  curl -fsSL https://opencode.ai/install | bash
  log_ok "OpenCode CLI zainstalowany."
}

install_cherry_studio() {
  if [[ -d "/Applications/Cherry Studio.app" && "$REINSTALL_APPS" -eq 0 ]]; then
    local ver
    ver="$(defaults read "/Applications/Cherry Studio.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo 'nieznana')"
    log_ok "Cherry Studio już zainstalowane (/Applications/Cherry Studio.app, v${ver})."
    return 0
  fi
  log_ok "Instaluję Cherry Studio przez Homebrew Cask (cherry-studio)..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] brew install --cask cherry-studio -> /Applications/Cherry Studio.app${RESET}\n"
    return 0
  fi
  if [[ "$REINSTALL_APPS" -eq 1 ]]; then
    brew reinstall --cask cherry-studio
  else
    brew install --cask cherry-studio
  fi
  xattr -dr com.apple.quarantine "/Applications/Cherry Studio.app" 2>/dev/null || true
  log_ok "Cherry Studio zainstalowane (/Applications/Cherry Studio.app)."
}

install_ghostty() {
  if [[ "$SKIP_GHOSTTY" -eq 1 ]]; then
    log_warn "Pomijam instalację Ghostty (--skip-ghostty)."
    return 0
  fi
  if [[ -d "/Applications/Ghostty.app" && "$REINSTALL_APPS" -eq 0 ]]; then
    local ver
    ver="$(defaults read "/Applications/Ghostty.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo 'nieznana')"
    log_ok "Ghostty już zainstalowane (/Applications/Ghostty.app, v${ver})."
    return 0
  fi
  log_ok "Instaluję Ghostty przez Homebrew Cask (ghostty)..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] brew install --cask ghostty -> /Applications/Ghostty.app${RESET}\n"
    return 0
  fi
  if [[ "$REINSTALL_APPS" -eq 1 ]]; then
    brew reinstall --cask ghostty
  else
    brew install --cask ghostty
  fi
  xattr -dr com.apple.quarantine "/Applications/Ghostty.app" 2>/dev/null || true
  log_ok "Ghostty zainstalowane (/Applications/Ghostty.app)."
}

SPLASH_BIN="/opt/homebrew/bin/splash-m1"
if [[ "$IS_M1_OR_M2" -eq 0 && ! -x "$SPLASH_BIN" ]]; then
  SPLASH_BIN="/opt/homebrew/bin/splash"
fi

if [[ "$SKIP_APPS" -eq 1 ]]; then
  log_warn "Pomijam instalację aplikacji (--skip-apps)."
else
  install_homebrew
  install_splash_engine
  install_splash_gui
  install_omlx_app
  install_hermes
  install_opencode
  install_cherry_studio
  install_ghostty
fi

# ==============================================================================
# KROK 3: Wybór katalogu modeli (istniejącego lub docelowego)
# ==============================================================================
log_step "3/6 Wybór katalogu modeli"

if [[ -z "$MODELS_DIR" ]]; then
  if [[ "$NON_INTERACTIVE" -eq 1 || "$DRY_RUN" -eq 1 ]]; then
    MODELS_DIR="$DEFAULT_MODELS_DIR"
  else
    printf "Podaj katalog, w którym znajdują się (lub mają być pobrane) modele\n"
    printf "  [Enter = %s]: " "$DEFAULT_MODELS_DIR"
    read -r user_models_dir || true
    MODELS_DIR="${user_models_dir:-$DEFAULT_MODELS_DIR}"
  fi
fi

# Rozwiń ~ na $HOME
MODELS_DIR="${MODELS_DIR/#\~/$HOME}"
if [[ "$DRY_RUN" -eq 0 ]]; then
  mkdir -p "$MODELS_DIR"
fi
log_ok "Katalog modeli: ${MODELS_DIR}"

# ==============================================================================
# KROK 4: Propozycja TOP 5 najlepszych modeli (pokrycie wszystkich 7 ról projektu)
# ==============================================================================
log_step "4/6 TOP 5 najlepszych modeli — pokrycie wszystkich 7 ról projektu"

# Definicja TOP 5 (spójna z HowTo_JakUzywac.md i GEMINI.md):
#   1) Qwen4-35B-A3B-oQ8e-mtp            — Lider 1M, Programista (build), Web Dev, DevOps, Zwykły Użytkownik
#   2) Qwen3.8-Flash-Next-oQ6e-mtp       — Architekt / Planner (Plan->Build), Programista, DevOps (lub na <160GB RAM: Inkling-2-Mini)
#   3) Qwen4-35B-A3B-Uncensored-oQ4e-mtp — Domyślny model startowy Splash (:8001, ~20 GB RAM Looped T=3) & Security Manager (Uncensored VLM 1M, 178 tok/s)
#   4) UI-Venus-1.5-30B-A3B-qx86-hi-mlx  — UI Designer (UX, WCAG, makiety) & Web Developer (Screenshot-to-Code)
#   5) Unlimited-OCR-2-8bit              — Sekretarka Biura (OCR faktur/PDF/tabel <PAGE><BLOCK>, 170 tok/s)

M1_REPO="mlx-community/Qwen4-35B-A3B-oQ8e-mtp"
M1_NAME="Qwen4-35B-A3B-oQ8e-mtp"
M1_RAM="~59 GB"
M1_ROLES="Programista (build) · Web Dev · DevOps (1M) · Zwykły Użytkownik [+Splash Looped T=3]"

if (( MEM_GB >= 160 )); then
  M2_REPO="Jundot/Qwen3.8-Flash-Next-oQ6e-mtp"
  M2_NAME="Qwen3.8-Flash-Next-oQ6e-mtp"
  M2_RAM="~141 GB"
  M2_ROLES="Architekt & Planner (agents.plan w OpenCode) · Programista · DevOps"
else
  M2_REPO="mlx-community/Inkling-2-Mini-oQ4e-mtp"
  M2_NAME="Inkling-2-Mini-oQ4e-mtp"
  M2_RAM="~16 GB"
  M2_ROLES="Lekki Architekt / Szybki Agent (dopasowany do ${MEM_GB} GB RAM, 3/3 PASS)"
fi

M3_REPO="dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
M3_NAME="Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
M3_RAM="~20 GB*"
M3_ROLES="Domyślny startowy Splash (:8001 Looped T=3, ~20 GB RAM / ~34 GB oMLX) · Security Manager (Uncensored VLM 1M, 178 tok/s)"

M4_REPO="nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx"
M4_NAME="UI-Venus-1.5-30B-A3B-qx86-hi-mlx"
M4_RAM="~30 GB"
M4_ROLES="UI Designer (audyt UX/WCAG/makiety) · Web Developer (Screenshot-to-Code)"

M5_REPO="mlx-community/Unlimited-OCR-2-8bit"
M5_NAME="Unlimited-OCR-2-8bit"
M5_RAM="~3.7 GB"
M5_ROLES="Sekretarka Biura (OCR v2 faktur, PDF, tabele <PAGE><BLOCK>, 170 tok/s)"

# Dodatki automatyczne pod Qwen4 (drafter DFlash2 + adapter Looped T=3/T=2)
DFLASH_QWEN4_REPO="incoai/Qwen4-35B-A3B-DFlash2"
LOOP_QWEN4_REPO="sliderforthewin/Looped-Qwen4-35B-A3B"

model_status_badge() {
  local repo="$1"
  if [[ -f "${MODELS_DIR}/${repo}/config.json" ]]; then
    printf "${GREEN}[NA DYSKU]${RESET}"
  else
    printf "${YELLOW}[DO POBRANIA]${RESET}"
  fi
}

echo ""
printf "${BOLD}Proponowane TOP 5 modeli (odzwierciedlenie wszystkich 7 ról z HowTo_JakUzywac.md):${RESET}\n"
printf "  ${BOLD}1)${RESET} %-58s (%-7s) %b\n     ${DIM}↳ %s${RESET}\n" "$M1_REPO" "$M1_RAM" "$(model_status_badge "$M1_REPO")" "$M1_ROLES"
printf "  ${BOLD}2)${RESET} %-58s (%-7s) %b\n     ${DIM}↳ %s${RESET}\n" "$M2_REPO" "$M2_RAM" "$(model_status_badge "$M2_REPO")" "$M2_ROLES"
printf "  ${BOLD}3)${RESET} %-58s (%-7s) %b\n     ${DIM}↳ %s${RESET}\n" "$M3_REPO" "$M3_RAM" "$(model_status_badge "$M3_REPO")" "$M3_ROLES"
printf "  ${BOLD}4)${RESET} %-58s (%-7s) %b\n     ${DIM}↳ %s${RESET}\n" "$M4_REPO" "$M4_RAM" "$(model_status_badge "$M4_REPO")" "$M4_ROLES"
printf "  ${BOLD}5)${RESET} %-58s (%-7s) %b\n     ${DIM}↳ %s${RESET}\n" "$M5_REPO" "$M5_RAM" "$(model_status_badge "$M5_REPO")" "$M5_ROLES"
printf "  ${DIM}+ przy wyborze Qwen4 (1 lub 3) automatycznie dołączany jest drafter %s (~0.8 GB) oraz adapter %s (~0.35 GB).${RESET}\n\n" "$DFLASH_QWEN4_REPO" "$LOOP_QWEN4_REPO"

if [[ "$SKIP_DOWNLOAD" -eq 1 ]]; then
  SELECT_ARG="none"
  log_warn "Pomijam pobieranie modeli (--skip-download). Skonfiguruję modele już obecne w ${MODELS_DIR}."
elif [[ -z "$SELECT_ARG" ]]; then
  if [[ "$NON_INTERACTIVE" -eq 1 || "$DRY_RUN" -eq 1 ]]; then
    SELECT_ARG="all"
  else
    printf "Które modele pobrać? Wpisz np. 'all', '1,3,5' lub 'none' (pomiń pobieranie) [all]: "
    read -r user_select || true
    SELECT_ARG="${user_select:-all}"
  fi
fi

SELECTED_REPOS=()
case "$SELECT_ARG" in
  none|NONE|0|"")
    log_ok "Wybrano: bez pobierania nowych modeli."
    ;;
  all|ALL)
    SELECTED_REPOS=("$M1_REPO" "$M2_REPO" "$M3_REPO" "$M4_REPO" "$M5_REPO")
    ;;
  *)
    IFS=',' read -ra PICKS <<< "$SELECT_ARG"
    for p in "${PICKS[@]}"; do
      p="$(echo "$p" | tr -d ' ')"
      case "$p" in
        1) SELECTED_REPOS+=("$M1_REPO") ;;
        2) SELECTED_REPOS+=("$M2_REPO") ;;
        3) SELECTED_REPOS+=("$M3_REPO") ;;
        4) SELECTED_REPOS+=("$M4_REPO") ;;
        5) SELECTED_REPOS+=("$M5_REPO") ;;
        *) log_warn "Ignoruję nieznany numer wyboru: $p" ;;
      esac
    done
    ;;
esac

# Jeśli wybrano którykolwiek Qwen4 (lub już leży na dysku), dołącz drafter DFlash2 + adapter Looped-Qwen4
NEED_QWEN4_EXTRAS=0
for r in ${SELECTED_REPOS[@]+"${SELECTED_REPOS[@]}"}; do
  if [[ "$r" == *Qwen4* ]]; then
    NEED_QWEN4_EXTRAS=1
  fi
done
if [[ "$NEED_QWEN4_EXTRAS" -eq 1 ]]; then
  SELECTED_REPOS+=("$DFLASH_QWEN4_REPO" "$LOOP_QWEN4_REPO")
fi

ensure_hf_cli() {
  if command -v hf >/dev/null 2>&1; then
    echo "hf"
    return 0
  fi
  if command -v huggingface-cli >/dev/null 2>&1; then
    echo "huggingface-cli"
    return 0
  fi
  local venv_dir="${HOME}/.omlx/tools/hf-venv"
  if [[ -x "${venv_dir}/bin/hf" ]]; then
    echo "${venv_dir}/bin/hf"
    return 0
  fi
  mkdir -p "${HOME}/.omlx/tools"
  python3 -m venv "$venv_dir"
  "${venv_dir}/bin/pip" install --quiet --upgrade pip
  "${venv_dir}/bin/pip" install --quiet "huggingface_hub[hf_xet]"
  if [[ -x "${venv_dir}/bin/hf" ]]; then
    echo "${venv_dir}/bin/hf"
  else
    echo "${venv_dir}/bin/huggingface-cli"
  fi
}

if [[ "${#SELECTED_REPOS[@]}" -gt 0 ]]; then
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "${DIM}[DRY-RUN] Pobrane zostałyby repozytoria HF do %s:${RESET}\n" "$MODELS_DIR"
    for r in "${SELECTED_REPOS[@]}"; do
      printf "${DIM}  - %s${RESET}\n" "$r"
    done
  else
    HF_BIN="$(ensure_hf_cli)"
    for r in "${SELECTED_REPOS[@]}"; do
      dst="${MODELS_DIR}/${r}"
      if [[ -f "${dst}/config.json" || -f "${dst}/mlx/default_t3/loop_adapter_mlx.json" ]]; then
        log_ok "Już obecny na dysku (pomijam): ${r}"
      else
        mkdir -p "$(dirname "$dst")"
        log_ok "Pobieram (z wznawianiem): ${r} → ${dst}"
        "$HF_BIN" download "$r" --local-dir "$dst"
      fi
    done
  fi
fi

# Zapewnienie tokenizer-compat dla lokalnych Qwen4 (wymagane przez Splash 1.8+)
patch_qwen4_tokenizer_compat() {
  python3 - "$MODELS_DIR" "$DRY_RUN" <<'PY'
import os, sys, shutil, urllib.request

models_dir = sys.argv[1]
dry_run = sys.argv[2] == "1"
base_url = "https://huggingface.co/Qwen/Qwen4-35B-A3B/resolve/main/tokenizer-compat"
files = ["tokenizer.json", "tokenizer_config.json", "chat_template.jinja"]

if not os.path.isdir(models_dir):
    sys.exit(0)

qwen4_dirs = []
for root, dirs, filenames in os.walk(models_dir):
    if "config.json" in filenames and "Qwen4-35B-A3B" in root and "DFlash" not in root and "Dflash" not in root and "Looped" not in root:
        qwen4_dirs.append(root)
        dirs[:] = []

for d in qwen4_dirs:
    needs = (not os.path.exists(os.path.join(d, "tokenizer.json"))) or (not os.path.exists(os.path.join(d, "chat_template.jinja")))
    if not needs:
        continue
    if dry_run:
        print(f"[DRY-RUN] Wgranie tokenizer-compat dla {d}")
        continue
    print(f"[OK] Wgrywam oficjalny tokenizer-compat Qwen4 do: {d}")
    tc = os.path.join(d, "tokenizer_config.json")
    bak = os.path.join(d, ".tokenizer_config.json.orig-qwen4")
    if os.path.exists(tc) and not os.path.exists(bak):
        shutil.copy2(tc, bak)
    for fname in files:
        data = urllib.request.urlopen(f"{base_url}/{fname}", timeout=30).read()
        with open(os.path.join(d, fname), "wb") as f:
            f.write(data)
PY
}
patch_qwen4_tokenizer_compat

# ==============================================================================
# KROK 5: Automatyczna konfiguracja oMLX, Splash/SplashControl, Hermesa, OpenCode, Cherry Studio i Ghostty
# ==============================================================================
log_step "5/6 Konfiguracja oMLX (:8000), Splash/SplashControl (:8001), Hermesa, OpenCode, Cherry Studio i Ghostty"

if [[ "$DRY_RUN" -eq 1 ]]; then
  printf "${DIM}[DRY-RUN] Konfiguracja:${RESET}\n"
  printf "${DIM}  - ~/.omlx/{settings.json,model_settings.json,model_profiles.json} (model_dir=%s, max_mem=%s, port=%s)${RESET}\n" "$MODELS_DIR" "$OMLX_MAX_MEM" "$OMLX_PORT"
  printf "${DIM}  - ~/Library/Application Support/SplashControl/splash-control-config.json (port=%s, splashPath=%s, maxMemory=%s, loopAdapter=qwen4-t3)${RESET}\n" "$SPLASH_PORT" "$SPLASH_BIN" "$SPLASH_MAX_MEM"
  printf "${DIM}  - ~/.cache/huggingface/hub/ bezkopiowe symlinki Qwen4 + incoai DFlash2${RESET}\n"
  printf "${DIM}  - ~/.hermes/{config.yaml,.env} (providers.omlx :%s + providers.splash :%s)${RESET}\n" "$OMLX_PORT" "$SPLASH_PORT"
  printf "${DIM}  - ~/.config/opencode/opencode.json (provider.omlx :%s + provider.splash_loop :%s + agents plan/build)${RESET}\n" "$OMLX_PORT" "$SPLASH_PORT"
  printf "${DIM}  - Cherry Studio: wstrzyknięcie providerów oMLX (:%s) + Splash (:%s) oraz manifest ~/.omlx/tools/cherry-providers.json${RESET}\n" "$OMLX_PORT" "$SPLASH_PORT"
  if [[ "$SKIP_GHOSTTY" -eq 0 ]]; then
    printf "${DIM}  - Ghostty: ~/.config/ghostty/{config,ghostty-tabs.sh} (ssh-env, window-save-state=always, 6 zakładek) + hook OSC 11 i alias gtabs w ~/.zshrc${RESET}\n"
  fi
else
  CFG_PYTHON="python3"
  if [[ -x "${HOME}/.hermes/hermes-agent/venv/bin/python3" ]]; then
    CFG_PYTHON="${HOME}/.hermes/hermes-agent/venv/bin/python3"
  fi
  "$CFG_PYTHON" - "$SCRIPT_DIR" "$MODELS_DIR" "$OMLX_MAX_MEM" "$SPLASH_MAX_MEM" "$SPLASH_BIN" "$OMLX_PORT" "$SPLASH_PORT" <<'PY'
import json, os, pathlib, re, secrets, shutil, subprocess, sys

repo_dir = pathlib.Path(sys.argv[1])
models_dir = pathlib.Path(sys.argv[2])
omlx_max_mem = sys.argv[3]
splash_max_mem = sys.argv[4]
splash_bin = sys.argv[5]
omlx_port = int(sys.argv[6])
splash_port = int(sys.argv[7])
home = pathlib.Path.home()

# ------------------------------------------------------------------
# 5.0 Wykryj wszystkie modele obecne w MODELS_DIR
# ------------------------------------------------------------------
found_models = {}  # folder_name -> {"owner_repo": ..., "path": Path}
for owner_dir in sorted(models_dir.iterdir()) if models_dir.is_dir() else []:
    if not owner_dir.is_dir() or owner_dir.name.startswith("."):
        continue
    # Przypadek: models_dir/owner/model/config.json
    if (owner_dir / "config.json").is_file():
        found_models[owner_dir.name] = {"owner_repo": owner_dir.name, "path": owner_dir}
        continue
    for m_dir in sorted(owner_dir.iterdir()):
        if not m_dir.is_dir() or m_dir.name.startswith("."):
            continue
        if (m_dir / "config.json").is_file():
            found_models[m_dir.name] = {
                "owner_repo": f"{owner_dir.name}/{m_dir.name}",
                "path": m_dir,
            }

# Wyklucz pomocnicze draftery z list czatowych
draft_markers = ("dflash", "dspark", "looped-qwen4")
chat_model_names = [
    name for name in found_models
    if not any(mk in name.lower() for mk in draft_markers)
]
print(f"[OK] Wykryto {len(chat_model_names)} modeli czatowych/VLM w {models_dir}")

# Znajdź drafter Qwen4 i adapter Looped-Qwen4 w MODELS_DIR
dflash_qwen4_path = None
for cand in ("incoai/Qwen4-35B-A3B-DFlash2", "RadixArk/Qwen4-35B-A3B-Dflash2"):
    p = models_dir / cand
    if p.is_dir():
        dflash_qwen4_path = str(p)
        break

loop_base = models_dir / "sliderforthewin" / "Looped-Qwen4-35B-A3B" / "mlx"

# ------------------------------------------------------------------
# 5.1 Zarządzanie kluczem API (bez wycieku w repo; zachowanie istniejącego)
# ------------------------------------------------------------------
omlx_dir = home / ".omlx"
omlx_dir.mkdir(parents=True, exist_ok=True)
hermes_dir = home / ".hermes"
hermes_dir.mkdir(parents=True, exist_ok=True)

api_key = ""
omlx_settings_dst = omlx_dir / "settings.json"
if omlx_settings_dst.exists():
    try:
        api_key = json.loads(omlx_settings_dst.read_text()).get("auth", {}).get("api_key", "")
    except Exception:
        api_key = ""
if not api_key or api_key.startswith("YOUR_"):
    env_p = hermes_dir / ".env"
    if env_p.exists():
        for line in env_p.read_text().splitlines():
            if line.startswith("OMLX_API_KEY="):
                val = line.split("=", 1)[1].strip().strip('"').strip("'")
                if val and not val.startswith("YOUR_"):
                    api_key = val
                    break
if not api_key or api_key.startswith("YOUR_"):
    api_key = "sk-omlx-" + secrets.token_hex(24)

# Zapisz OMLX_API_KEY do ~/.hermes/.env (zachowując pozostałe zmienne)
hermes_env = hermes_dir / ".env"
env_lines = hermes_env.read_text().splitlines() if hermes_env.exists() else []
updated_env = False
for i, line in enumerate(env_lines):
    if line.startswith("OMLX_API_KEY="):
        env_lines[i] = f"OMLX_API_KEY={api_key}"
        updated_env = True
        break
if not updated_env:
    env_lines.append(f"OMLX_API_KEY={api_key}")
hermes_env.write_text("\n".join(env_lines) + "\n")
os.chmod(hermes_env, 0o600)

# ------------------------------------------------------------------
# 5.2 Konfiguracja oMLX (~/.omlx/settings.json, model_settings.json, model_profiles.json)
# ------------------------------------------------------------------
src_settings = json.loads((repo_dir / "settings.json").read_text())
src_settings["model_dir"] = str(models_dir)
src_settings.setdefault("server", {})["port"] = omlx_port
src_settings.setdefault("memory", {})["max_model_memory"] = omlx_max_mem
src_settings.setdefault("auth", {})["api_key"] = api_key
omlx_settings_dst.write_text(json.dumps(src_settings, indent=2, ensure_ascii=False) + "\n")

if (repo_dir / "model_profiles.json").exists():
    shutil.copy2(repo_dir / "model_profiles.json", omlx_dir / "model_profiles.json")

repo_ms = json.loads((repo_dir / "model_settings.variant1-single-model.json").read_text())
repo_models_map = repo_ms.get("models", {})
out_models_map = {}

# Zachowaj ustawienia z repo dla modeli wykrytych w MODELS_DIR (lub wszystkie jeśli MODELS_DIR pusty)
target_names = chat_model_names if chat_model_names else list(repo_models_map.keys())
for mname in target_names:
    if mname in repo_models_map:
        entry = json.loads(json.dumps(repo_models_map[mname]))
        if "Qwen4-35B-A3B" in mname and dflash_qwen4_path:
            entry["dflash_draft_model"] = dflash_qwen4_path
        out_models_map[mname] = entry

# Ustaw is_default na najlepszy dostępny model
preferred_defaults = [
    "Qwen4-35B-A3B-oQ8e-mtp",
    "Qwen3.8-Flash-Next-oQ5e-mtp",
    "Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp",
    "Qwen4-35B-A3B-Uncensored-oQ4e-mtp",
    "Inkling-2-Mini-oQ4e-mtp",
]
chosen_default = None
for cand in preferred_defaults:
    if cand in out_models_map:
        chosen_default = cand
        break
if not chosen_default and out_models_map:
    chosen_default = next(iter(out_models_map))

for k, v in out_models_map.items():
    v["is_default"] = (k == chosen_default)

repo_ms["models"] = out_models_map
(omlx_dir / "model_settings.json").write_text(json.dumps(repo_ms, indent=2, ensure_ascii=False) + "\n")
print(f"[OK] oMLX skonfigurowany (~/.omlx/): {len(out_models_map)} modeli, domyślny={chosen_default}, port={omlx_port}")

# ------------------------------------------------------------------
# 5.3 Konfiguracja Splash & SplashControl GUI (port 8001 + HF symlinki)
# ------------------------------------------------------------------
sc_dir = home / "Library" / "Application Support" / "SplashControl"
sc_dir.mkdir(parents=True, exist_ok=True)
la_dir = sc_dir / "loop-adapters"
la_dir.mkdir(parents=True, exist_ok=True)

t3_link = la_dir / "qwen4-t3"
if (loop_base / "default_t3").is_dir():
    for alias, sub in (("qwen4-t3", "default_t3"), ("qwen4-t2", "default_t2")):
        src = loop_base / sub
        dst = la_dir / alias
        if src.is_dir():
            if dst.is_symlink() or dst.exists():
                dst.unlink()
            dst.symlink_to(src)

# Bezkopiowe snapshoty HF cache dla wszystkich lokalnych Qwen4 + incoai DFlash2
hub_dir = home / ".cache" / "huggingface" / "hub"
hub_dir.mkdir(parents=True, exist_ok=True)

qwen4_splash_entries = []  # list of (splash_id, path, language_only)
for mname, info in found_models.items():
    if "Qwen4-35B-A3B" in mname and not any(mk in mname.lower() for mk in draft_markers):
        splash_id = info["owner_repo"]
        lang_only = False
        if mname == "Qwen4-35B-A3B-abliterated-MLX-43GB":
            splash_id = "orcarouter/Qwen4-35B-A3B-abliterated-MLX"
            lang_only = True
        qwen4_splash_entries.append((splash_id, info["path"], lang_only))

def link_hf_snapshot(repo_id: str, target_dir: pathlib.Path):
    hub_name = "models--" + repo_id.replace("/", "--")
    base = hub_dir / hub_name
    refs_dir = base / "refs"
    snaps_dir = base / "snapshots"
    refs_dir.mkdir(parents=True, exist_ok=True)
    snaps_dir.mkdir(parents=True, exist_ok=True)
    ref_main = refs_dir / "main"
    rev = ref_main.read_text().strip() if ref_main.is_file() else ""
    if not re.fullmatch(r"[0-9a-f]{40}", rev):
        rev = "1111111111111111111111111111111111111111"
        ref_main.write_text(rev)
    snap = snaps_dir / rev
    if snap.is_symlink():
        snap.unlink()
    snap.mkdir(parents=True, exist_ok=True)
    for item in target_dir.iterdir():
        if item.name.startswith("."):
            continue
        dst = snap / item.name
        if dst.is_symlink():
            dst.unlink()
        if not dst.exists():
            dst.symlink_to(item)

for sid, mpath, _ in qwen4_splash_entries:
    link_hf_snapshot(sid, mpath)
if dflash_qwen4_path and "incoai" in dflash_qwen4_path:
    link_hf_snapshot("incoai/Qwen4-35B-A3B-DFlash2", pathlib.Path(dflash_qwen4_path))

sc_cfg_path = sc_dir / "splash-control-config.json"
sc_cfg = json.loads(sc_cfg_path.read_text()) if sc_cfg_path.exists() else {}
primary_splash_model = qwen4_splash_entries[0][0] if qwen4_splash_entries else "dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
for preferred_splash in (
    "dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp",
    "mlx-community/Qwen4-35B-A3B-oQ8e-mtp",
    "mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp",
):
    if any(sid == preferred_splash for sid, _, _ in qwen4_splash_entries):
        primary_splash_model = preferred_splash
        break

ts_allowed_hosts = []
ts_bin = shutil.which("tailscale") or ("/usr/local/bin/tailscale" if pathlib.Path("/usr/local/bin/tailscale").exists() else None)
if ts_bin:
    try:
        r_ip = subprocess.run([ts_bin, "ip", "-4"], capture_output=True, text=True, timeout=3)
        if r_ip.returncode == 0 and r_ip.stdout.strip():
            ts_allowed_hosts.append(r_ip.stdout.strip().splitlines()[0].strip())
        r_st = subprocess.run([ts_bin, "status", "--json"], capture_output=True, text=True, timeout=3)
        if r_st.returncode == 0:
            ts_dns = (json.loads(r_st.stdout).get("Self", {}).get("DNSName") or "").rstrip(".")
            if ts_dns:
                ts_allowed_hosts.append(ts_dns)
    except Exception:
        pass

sc_cfg.update({
    "port": splash_port,
    "splashPath": splash_bin,
    "model": primary_splash_model,
    "autoStart": True,
    "servedModelName": "default",
    "announceServedName": False,
    "maxContext": "1M",
    "maxMemory": splash_max_mem,
    "maxCacheDisk": "16G",
    "kvFormat": "int8",
    "strictThinking": True,
    "loopAdapterEnabled": t3_link.exists(),
    "loopAdapter": str(t3_link) if t3_link.exists() else "",
    "extraArgs": "--offline",
    "stopOnQuit": True,
    "showTrayTps": True,
})
if ts_allowed_hosts:
    sc_cfg["allowedHost"] = " ".join(ts_allowed_hosts)
profiles = sc_cfg.setdefault("profilesByModel", {})
for sid, _, lang_only in qwen4_splash_entries:
    profiles[sid] = {
        "computeMode": "balanced",
        "id": "auto",
        "kvFormat": "int8",
        "languageOnly": lang_only,
        "loopAdapter": str(t3_link) if t3_link.exists() else "",
        "loopAdapterEnabled": t3_link.exists(),
    }
sc_cfg_text = json.dumps(sc_cfg, indent=2) + "\n"
sc_cfg_path.write_text(sc_cfg_text)
(sc_dir / "splash-control-config.golden.json").write_text(sc_cfg_text)
print(f"[OK] SplashControl GUI skonfigurowane (port={splash_port}, {len(qwen4_splash_entries)} wariantów Qwen4, loop={t3_link.exists()})")

# ------------------------------------------------------------------
# 5.4 Konfiguracja Hermes Agent (~/.hermes/config.yaml)
# ------------------------------------------------------------------
try:
    import yaml
except ImportError:
    yaml = None

src_hermes_path = repo_dir / "config.variant1-single-model.yaml"
if yaml is not None and src_hermes_path.exists():
    hcfg = yaml.safe_load(src_hermes_path.read_text())
    hcfg.setdefault("model", {})["default"] = chosen_default or hcfg["model"]["default"]
    hcfg["model"]["base_url"] = f"http://127.0.0.1:{omlx_port}/v1"

    omlx_p = hcfg.setdefault("providers", {}).setdefault("omlx", {})
    omlx_p["base_url"] = f"http://127.0.0.1:{omlx_port}/v1"
    omlx_p["default_model"] = hcfg["model"]["default"]
    if chat_model_names:
        repo_h_models = omlx_p.get("models", {})
        filtered = {}
        for m in chat_model_names:
            if m in repo_h_models:
                filtered[m] = repo_h_models[m]
            else:
                filtered[m] = {"context_window": 262144, "context_length": 262144, "max_tokens": 32768}
        if filtered:
            omlx_p["models"] = filtered

    splash_models_h = {}
    if qwen4_splash_entries:
        splash_models_h["default"] = {
            "name": "Qwen 4 Looped",
            "context_window": 1048576,
            "context_length": 1048576,
            "max_tokens": 32768,
            "supports_vision": True,
        }
        hcfg["providers"]["splash"] = {
            "name": "Splash",
            "base_url": f"http://127.0.0.1:{splash_port}/v1",
            "api_key": "local",
            "api_mode": "chat_completions",
            "default_model": "default",
            "models": splash_models_h,
        }
    (hermes_dir / "config.yaml").write_text(yaml.safe_dump(hcfg, sort_keys=False, allow_unicode=True))
    print(f"[OK] Hermes skonfigurowany (~/.hermes/config.yaml): omlx={len(omlx_p.get('models', {}))}, splash={len(splash_models_h)}")
else:
    shutil.copy2(src_hermes_path, hermes_dir / "config.yaml")
    print("[OK] Hermes skonfigurowany (skopiowano szablon config.variant1-single-model.yaml).")

# Wgranie wersjonowanych plików SOUL.md i profili z hermes_profiles/ (Developer, research, ops, office, assistant)
hp_dir = repo_dir / "hermes_profiles"
if hp_dir.is_dir():
    dev_soul = hp_dir / "developer" / "SOUL.md"
    if dev_soul.is_file():
        shutil.copy2(dev_soul, hermes_dir / "SOUL.md")
        os.chmod(hermes_dir / "SOUL.md", 0o600)
    profile_defaults = {
        "research": "qwen4-huihui-hermes",
        "ops": "qwen4-huihui-hermes",
        "office": "qwen4-swift-hermes",
        "assistant": "qwen4-uncensored-hermes",
    }
    for prof_name, prof_model in profile_defaults.items():
        p_src = hp_dir / prof_name
        if not p_src.is_dir():
            continue
        p_dst = hermes_dir / "profiles" / prof_name
        p_dst.mkdir(parents=True, exist_ok=True)
        if (p_src / "SOUL.md").is_file():
            shutil.copy2(p_src / "SOUL.md", p_dst / "SOUL.md")
            os.chmod(p_dst / "SOUL.md", 0o600)
        if (p_src / "profile.yaml").is_file() and not (p_dst / "profile.yaml").exists():
            shutil.copy2(p_src / "profile.yaml", p_dst / "profile.yaml")
        if (p_src / "scripts").is_dir():
            (p_dst / "scripts").mkdir(parents=True, exist_ok=True)
            for sc in (p_src / "scripts").iterdir():
                if sc.is_file():
                    shutil.copy2(sc, p_dst / "scripts" / sc.name)
                    os.chmod(p_dst / "scripts" / sc.name, 0o755)
        if (p_src / "skills").is_dir():
            shutil.copytree(p_src / "skills", p_dst / "skills", dirs_exist_ok=True)
        if not (p_dst / "config.yaml").exists() and (hermes_dir / "config.yaml").is_file():
            if yaml is not None:
                pcfg = yaml.safe_load((hermes_dir / "config.yaml").read_text()) or {}
                if prof_model in ((pcfg.get("providers") or {}).get("splash") or {}).get("models", {}):
                    pcfg.setdefault("model", {})["default"] = prof_model
                    pcfg["model"]["provider"] = "splash"
                (p_dst / "config.yaml").write_text(yaml.safe_dump(pcfg, sort_keys=False, allow_unicode=True))
            else:
                shutil.copy2(hermes_dir / "config.yaml", p_dst / "config.yaml")
    print("[OK] Profile Hermesa (Developer, research, ops, office, assistant) zsynchronizowane z hermes_profiles/.")

# ------------------------------------------------------------------
# 5.5 Konfiguracja OpenCode (~/.config/opencode/opencode.json)
# ------------------------------------------------------------------
oc_dir = home / ".config" / "opencode"
oc_dir.mkdir(parents=True, exist_ok=True)

# Słownik znanych metadanych modeli (uzupełniany dla dowolnych wykrytych modeli)
known_oc_models = {
    "Qwen4-35B-A3B-oQ8e-mtp": ("Qwen4-35B-A3B-oQ8e-mtp (Qwen 4 · 8-bit · 1M · DFlash2 · VLM)", ["text", "image"], 1048576, 32768),
    "Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp": ("Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp (Qwen 4 · Abliterated 8-bit · 1M · VLM)", ["text", "image"], 1048576, 32768),
    "Qwen4-35B-A3B-Uncensored-oQ4e-mtp": ("Qwen4-35B-A3B-Uncensored-oQ4e-mtp (Qwen 4 · Uncensored 4-bit · 1M · VLM)", ["text", "image"], 1048576, 32768),
    "Qwen4-35B-A3B-abliterated-MLX-43GB": ("Qwen4-35B-A3B-abliterated-MLX-43GB (Qwen 4 · Abliterated 5/6/8-bit · 1M)", ["text"], 1048576, 32768),
    "Qwen3.8-Flash-Next-oQ6e-mtp": ("Qwen3.8-Flash-Next-oQ6e-mtp (Qwen 3.8 Flash · 6-bit · Planner · VLM)", ["text", "image"], 262144, 32768),
    "Qwen3.8-Flash-Next-oQ5e-mtp": ("Qwen3.8-Flash-Next-oQ5e-mtp (Qwen 3.8 Flash · 5-bit · MTP · VLM)", ["text", "image"], 262144, 32768),
    "Inkling-2-Mini-oQ4e-mtp": ("Inkling-2-Mini-oQ4e-mtp (Inkling 2 Mini · 4-bit · DFlash2 · VLM)", ["text", "image"], 262144, 32768),
    "UI-Venus-1.5-30B-A3B-qx86-hi-mlx": ("UI-Venus-1.5-30B-A3B-qx86-hi-mlx (UI Designer & GUI · VLM)", ["text", "image"], 262144, 16384),
    "Unlimited-OCR-2-8bit": ("Unlimited-OCR-2-8bit (OCR v2 · faktury & tabele · 128k)", ["text", "image"], 131072, 8192),
    "GLM-OCR-8bit": ("GLM-OCR-8bit (Lekki OCR v2 · 1.5 GB · 128k)", ["text", "image"], 131072, 8192),
}

oc_omlx_models = {}
for m in (chat_model_names if chat_model_names else list(known_oc_models.keys())[:5]):
    if m in known_oc_models:
        label, mods, ctx, out = known_oc_models[m]
    else:
        label, mods, ctx, out = (m, ["text"], 262144, 32768)
    oc_omlx_models[m] = {
        "name": label,
        "modalities": {"input": mods, "output": ["text"]},
        "limit": {"context": ctx, "output": out},
    }

oc_splash_models = {}
if qwen4_splash_entries:
    oc_splash_models["default"] = {
        "name": "Qwen 4 Looped (Splash T=3 · 72L · 1M · VLM)",
        "modalities": {"input": ["text", "image"], "output": ["text"]},
        "limit": {"context": 1048576, "output": 32768},
    }

plan_model = "omlx/Qwen3.8-Flash-Next-oQ6e-mtp" if "Qwen3.8-Flash-Next-oQ6e-mtp" in oc_omlx_models else f"omlx/{chosen_default}"
build_model = f"omlx/{chosen_default}" if chosen_default else f"omlx/{next(iter(oc_omlx_models))}"

oc_cfg = {
    "$schema": "https://opencode.ai/config.json",
    "provider": {
        "omlx": {
            "npm": "@ai-sdk/openai-compatible",
            "name": "oMLX",
            "options": {
                "baseURL": f"http://127.0.0.1:{omlx_port}/v1",
                "apiKey": api_key,
            },
            "models": oc_omlx_models,
        }
    },
    "model": build_model,
    "agents": {
        "plan": {
            "model": plan_model,
            "system": (
                "You are the architectural planner preparing an unambiguous execution blueprint "
                "for a fast local executor model (Qwen4-35B-A3B, 1M context). Always inspect the actual "
                "repository files before proposing changes. Specify exact file paths, target symbols, "
                "invariants, explicit Non-Goals, ordered steps, and verification commands."
            ),
        },
        "build": {
            "model": build_model,
        },
    },
}
if oc_splash_models:
    oc_cfg["provider"]["splash_loop"] = {
        "npm": "@ai-sdk/openai-compatible",
        "name": f"Splash Looped-Qwen4 (:{splash_port})",
        "options": {
            "baseURL": f"http://127.0.0.1:{splash_port}/v1",
            "apiKey": "local",
        },
        "models": oc_splash_models,
    }

(oc_dir / "opencode.json").write_text(json.dumps(oc_cfg, indent=2, ensure_ascii=False) + "\n")
print(f"[OK] OpenCode skonfigurowany (~/.config/opencode/opencode.json): omlx={len(oc_omlx_models)}, splash_loop={len(oc_splash_models)}")

# ------------------------------------------------------------------
# 5.6 Manifest providerów dla Cherry Studio (oMLX :8000 + Splash :8001)
# ------------------------------------------------------------------
cherry_omlx_models = []
for m, mmeta in oc_omlx_models.items():
    mtypes = []
    if "image" in mmeta["modalities"]["input"]:
        mtypes.append("vision")
    if not any(tag in m.lower() for tag in ("ocr", "docling", "kev-9b")):
        mtypes.append("reasoning")
    group = "OCR Local" if any(tag in m.lower() for tag in ("ocr", "docling")) else ("Qwen4 Local" if "qwen4" in m.lower() else "oMLX Local")
    cherry_omlx_models.append({
        "id": m,
        "provider": "omlx",
        "name": mmeta["name"],
        "group": group,
        "type": mtypes or ["reasoning"],
        "context_window": mmeta["limit"]["context"],
        "max_output_tokens": mmeta["limit"]["output"],
    })

cherry_splash_models = []
if qwen4_splash_entries:
    cherry_splash_models.append({
        "id": "default",
        "provider": "splash",
        "name": "Qwen 4 Looped",
        "group": "Splash Looped T=3",
        "type": ["vision", "reasoning"],
        "context_window": 1048576,
        "max_output_tokens": 32768,
    })

cherry_providers = [
    {
        "id": "omlx",
        "type": "openai",
        "name": f"oMLX (Local :{omlx_port})",
        "apiKey": api_key,
        "apiHost": f"http://127.0.0.1:{omlx_port}/v1",
        "models": cherry_omlx_models,
        "isSystem": False,
        "enabled": True,
    }
]
if cherry_splash_models:
    cherry_providers.append({
        "id": "splash",
        "type": "openai",
        "name": f"Splash (Looped-Qwen4 :{splash_port})",
        "apiKey": "local",
        "apiHost": f"http://127.0.0.1:{splash_port}/v1",
        "models": cherry_splash_models,
        "isSystem": False,
        "enabled": True,
    })

cherry_default = cherry_omlx_models[0] if cherry_omlx_models else None
for cm in cherry_omlx_models:
    if cm["id"] == chosen_default:
        cherry_default = cm
        break

tools_dir = omlx_dir / "tools"
tools_dir.mkdir(parents=True, exist_ok=True)
cherry_manifest_path = tools_dir / "cherry-providers.json"
cherry_manifest_path.write_text(json.dumps({
    "providers": cherry_providers,
    "defaultModel": cherry_default,
}, indent=2, ensure_ascii=False) + "\n")
os.chmod(cherry_manifest_path, 0o600)
print(f"[OK] Manifest Cherry Studio zapisany ({cherry_manifest_path}): omlx={len(cherry_omlx_models)}, splash={len(cherry_splash_models)}")
PY

  # Rejestracja wykrytych modeli Qwen4 w ~/Library/Application Support/Splash/models/ dla GUI SplashControl
  if [[ "$SKIP_SPLASH_REGISTER" -eq 0 && -x "$SPLASH_BIN" ]]; then
    log_ok "Rejestruję lokalne modele Qwen4 w katalogu Splash GUI (manifesty SHA-256 --offline)..."
    python3 - "$SPLASH_BIN" <<'PY'
import json, os, pathlib, subprocess, time, sys

splash_bin = sys.argv[1]
sc_cfg = pathlib.Path.home() / "Library/Application Support/SplashControl/splash-control-config.json"
splash_models = pathlib.Path.home() / "Library/Application Support/Splash/models"
if not sc_cfg.exists():
    sys.exit(0)
profiles = json.loads(sc_cfg.read_text()).get("profilesByModel", {})
for mid, pcfg in profiles.items():
    if "Qwen4" not in mid:
        continue
    target_link = splash_models / mid
    if target_link.exists():
        continue
    cmd = [splash_bin, "serve", "--model", mid, "--port", "8009", "--offline"]
    if pcfg.get("languageOnly"):
        cmd.append("--language-only")
    proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    for _ in range(180):
        if target_link.exists() or proc.poll() is not None:
            break
        time.sleep(0.5)
    try:
        os.killpg(os.getpgid(proc.pid), 15)
    except Exception:
        pass
    try:
        proc.wait(timeout=5)
    except Exception:
        try:
            os.killpg(os.getpgid(proc.pid), 9)
        except Exception:
            pass
print("[OK] Rejestracja modeli w SplashControl zakończona.")
PY
  fi

  # Automatyczna konfiguracja Cherry Studio (provider oMLX :8000 + provider Splash :8001)
  configure_cherry_studio() {
    local cherry_bin="/Applications/Cherry Studio.app/Contents/MacOS/Cherry Studio"
    local manifest="${HOME}/.omlx/tools/cherry-providers.json"
    local sqlite_db="${HOME}/Library/Application Support/CherryStudio/Data/cherrystudio.sqlite"
    local cdp_port=9229

    if [[ ! -f "$manifest" ]]; then
      log_warn "Brak manifestu Cherry Studio ($manifest)."
      return 0
    fi
    if [[ ! -x "$cherry_bin" ]]; then
      log_warn "Cherry Studio nie jest zainstalowane pod /Applications/Cherry Studio.app — manifest zapisany w ${manifest}."
      return 0
    fi

    log_ok "Konfiguruję Cherry Studio (provider oMLX :${OMLX_PORT} + provider Splash :${SPLASH_PORT})..."

    # Na świeżym Macu uruchom na kilka sekund Cherry Studio, aby zainicjalizowało bazę SQLite v2.x
    if [[ ! -f "$sqlite_db" ]]; then
      open -a "/Applications/Cherry Studio.app" >/dev/null 2>&1 || true
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        [[ -f "$sqlite_db" ]] && break
        sleep 1
      done
    fi

    pkill -TERM -f "Cherry Studio" 2>/dev/null || true
    sleep 2
    pkill -KILL -f "Cherry Studio" 2>/dev/null || true
    sleep 1

    # Ścieżka główna: natywna baza SQLite Cherry Studio v2.x (user_provider + user_model)
    if [[ -f "$sqlite_db" ]]; then
      if python3 - "$sqlite_db" "$manifest" <<'PYEOF'
import json, sqlite3, sys, time, uuid

db_path, manifest_path = sys.argv[1], sys.argv[2]
data = json.load(open(manifest_path))
providers = data.get("providers", [])
now_ms = int(time.time() * 1000)

con = sqlite3.connect(db_path)
tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()}
if not {"user_provider", "user_model"}.issubset(tables):
    con.close()
    sys.exit(2)

con.execute("PRAGMA foreign_keys = ON;")

for p in providers:
    pid = p["id"]
    base_url = p["apiHost"].removesuffix("/v1")
    api_keys = json.dumps([{"id": str(uuid.uuid4()), "key": p["apiKey"], "isEnabled": True}], separators=(",", ":"))
    ep_cfg = json.dumps({
        "anthropic-messages": {
            "adapterFamily": "anthropic",
            "baseUrl": base_url,
        },
        "openai-chat-completions": {
            "adapterFamily": "openai-compatible",
            "baseUrl": base_url,
            "reasoningFormat": {"type": "openai-chat"},
        },
        "openai-responses": {
            "adapterFamily": "open-responses",
            "baseUrl": base_url,
        },
    }, separators=(",", ":"))
    preset_id = "omlx"
    default_ep = "openai-responses"
    order_key = "aS" if pid == "omlx" else "aS5"
    model_eps = json.dumps(["openai-responses", "openai-chat-completions", "anthropic-messages"], separators=(",", ":"))

    con.execute("""
    INSERT INTO user_provider (
        provider_id, preset_provider_id, name, logo_key,
        endpoint_configs, default_chat_endpoint, api_keys,
        auth_config, provider_settings, is_enabled, order_key,
        created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(provider_id) DO UPDATE SET
        preset_provider_id = excluded.preset_provider_id,
        name = excluded.name,
        endpoint_configs = excluded.endpoint_configs,
        default_chat_endpoint = excluded.default_chat_endpoint,
        api_keys = excluded.api_keys,
        is_enabled = 1,
        updated_at = excluded.updated_at
    """, (
        pid, preset_id, p["name"], None,
        ep_cfg, default_ep, api_keys,
        None, None, 1, order_key,
        now_ms, now_ms,
    ))

    for idx, m in enumerate(p.get("models", [])):
        row_id = f"{pid}::{m['id']}"
        mtypes = m.get("type") or []
        cap_list = []
        if "reasoning" in mtypes:
            cap_list.extend(["function-call", "reasoning"])
        if "vision" in mtypes:
            cap_list.extend(["image-recognition", "file-input"])
        caps = json.dumps(cap_list, separators=(",", ":"))
        okey = f"a{idx}" if idx < 10 else f"b{idx:02d}"
        con.execute("""
        INSERT INTO user_model (
            id, provider_id, model_id, preset_model_id, name, description, "group",
            capabilities, input_modalities, output_modalities, endpoint_types,
            context_window, max_input_tokens, max_output_tokens, supports_streaming,
            reasoning, parameters, pricing, is_enabled, is_hidden, is_deprecated,
            order_key, notes, created_at, updated_at, input_modalities_explicit, custom_parameters
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            "group" = excluded."group",
            capabilities = excluded.capabilities,
            endpoint_types = excluded.endpoint_types,
            context_window = excluded.context_window,
            max_output_tokens = excluded.max_output_tokens,
            is_enabled = 1,
            is_hidden = 0,
            updated_at = excluded.updated_at
        """, (
            row_id, pid, m["id"], None, m["name"], None, m.get("group") or pid,
            caps, None, None, model_eps,
            m.get("context_window") or 262144, None, m.get("max_output_tokens") or 32768, 1,
            None, None, None, 1, 0, 0,
            okey, None, now_ms, now_ms, 0, None,
        ))

# Włącz domyślne wyszukiwanie w internecie (exa-mcp + jina) na domyślnym asystencie czatu
if "assistant" in tables:
    for aid, asettings in con.execute("SELECT id, settings FROM assistant").fetchall():
        try:
            s = json.loads(asettings or "{}")
            s["enableWebSearch"] = True
            con.execute("UPDATE assistant SET settings = ?, updated_at = ? WHERE id = ?", (json.dumps(s, separators=(",", ":")), now_ms, aid))
        except Exception:
            pass

con.commit()
con.close()
PYEOF
      then
        log_ok "Cherry Studio v2.x skonfigurowane natywnie w SQLite (providery 'oMLX :${OMLX_PORT}' + 'Splash :${SPLASH_PORT}')!"
        return 0
      fi
    fi

    # Fallback dla starszych wersji Cherry Studio v1.x: lokalne CDP localStorage['persist:cherry-studio']
    "$cherry_bin" --remote-debugging-port="${cdp_port}" >/dev/null 2>&1 &
    local cherry_pid=$!

    local cdp_ok=0
    if python3 - "$cdp_port" "$manifest" <<'PYEOF'
import base64, json, os, socket, struct, sys, time, urllib.parse, urllib.request

port = int(sys.argv[1])
data = json.load(open(sys.argv[2]))
providers_to_upsert = data.get("providers", [])
default_model_obj = data.get("defaultModel")

ws_url = None
for _ in range(30):
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=2) as r:
            targets = json.loads(r.read().decode("utf-8"))
        for t in targets:
            if t.get("type") == "page" and t.get("webSocketDebuggerUrl"):
                ws_url = t["webSocketDebuggerUrl"]
                break
        if ws_url:
            break
    except Exception:
        pass
    time.sleep(0.5)

if not ws_url:
    sys.exit(2)

parsed = urllib.parse.urlparse(ws_url)
sock = socket.create_connection((parsed.hostname, parsed.port), timeout=10)
ws_key = base64.b64encode(os.urandom(16)).decode("ascii")
req = (
    f"GET {parsed.path} HTTP/1.1\r\n"
    f"Host: {parsed.hostname}:{parsed.port}\r\n"
    f"Upgrade: websocket\r\n"
    f"Connection: Upgrade\r\n"
    f"Sec-WebSocket-Key: {ws_key}\r\n"
    f"Sec-WebSocket-Version: 13\r\n\r\n"
)
sock.sendall(req.encode("ascii"))
buf = b""
while b"\r\n\r\n" not in buf:
    chunk = sock.recv(4096)
    if not chunk:
        sys.exit(3)
    buf += chunk
rest = buf.split(b"\r\n\r\n", 1)[1]

def ws_send(text: str):
    payload = text.encode("utf-8")
    mask = os.urandom(4)
    header = bytearray([0x81])
    n = len(payload)
    if n < 126:
        header.append(0x80 | n)
    elif n < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack("!Q", n))
    header.extend(mask)
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    sock.sendall(bytes(header) + masked)

def recv_exact(n: int) -> bytes:
    global rest
    while len(rest) < n:
        chunk = sock.recv(4096)
        if not chunk:
            raise EOFError("WebSocket closed")
        rest += chunk
    out, rest = rest[:n], rest[n:]
    return out

def ws_recv() -> str:
    while True:
        b1, b2 = recv_exact(2)
        opcode = b1 & 0x0F
        length = b2 & 0x7F
        if length == 126:
            length = struct.unpack("!H", recv_exact(2))[0]
        elif length == 127:
            length = struct.unpack("!Q", recv_exact(8))[0]
        payload = recv_exact(length)
        if opcode == 0x8:
            raise EOFError("Close frame")
        if opcode == 0x1:
            return payload.decode("utf-8")

def cdp_eval(expr: str, call_id: int):
    ws_send(json.dumps({
        "id": call_id,
        "method": "Runtime.evaluate",
        "params": {"expression": expr, "returnByValue": True},
    }))
    while True:
        msg = json.loads(ws_recv())
        if msg.get("id") == call_id:
            return msg.get("result", {}).get("result", {}).get("value")

for _ in range(25):
    if cdp_eval("Boolean(localStorage.getItem('persist:cherry-studio'))", 1):
        break
    time.sleep(0.5)

js_patch = f"""
(() => {{
  const raw = localStorage.getItem('persist:cherry-studio');
  if (!raw) return 'NO_STATE';
  const state = JSON.parse(raw);
  const llm = JSON.parse(state.llm || '{{}}');
  const incoming = {json.dumps(providers_to_upsert)};
  const defaultModel = {json.dumps(default_model_obj)};

  const providers = Array.isArray(llm.providers) ? llm.providers : [];
  for (const prov of incoming.slice().reverse()) {{
    const idx = providers.findIndex(p => p.id === prov.id);
    if (idx >= 0) {{
      providers[idx] = {{ ...providers[idx], ...prov }};
    }} else {{
      providers.unshift(prov);
    }}
  }}
  llm.providers = providers;
  if (defaultModel) {{
    llm.defaultModel = defaultModel;
    llm.quickModel = defaultModel;
    llm.topicNamingModel = defaultModel;
    llm.translateModel = defaultModel;
  }}

  state.llm = JSON.stringify(llm);
  localStorage.setItem('persist:cherry-studio', JSON.stringify(state));
  return 'OK';
}})()
"""

res = cdp_eval(js_patch, 2)
sock.close()
sys.exit(0 if res == "OK" else 4)
PYEOF
    then
      cdp_ok=1
    fi

    kill "$cherry_pid" 2>/dev/null || true
    pkill -f "Cherry Studio" 2>/dev/null || true
    sleep 2

    if [[ "$cdp_ok" -eq 1 ]]; then
      log_ok "Cherry Studio skonfigurowane automatycznie: providery 'oMLX (:${OMLX_PORT})' oraz 'Splash (:${SPLASH_PORT})'!"
      return 0
    fi

    # Fallback: oficjalne deeplinki cherrystudio://providers/api-keys dla oMLX i Splash
    log_warn "Automatyczny zapis CDP niedostępny — otwieram deeplinki importu cherrystudio:// dla oMLX i Splash..."
    open -a "/Applications/Cherry Studio.app" || true
    sleep 3
    python3 - "$manifest" <<'PYEOF' | while IFS= read -r link; do
import base64, json, sys, urllib.parse
data = json.load(open(sys.argv[1]))
for p in data.get("providers", []):
    cfg = {
        "id": p["id"],
        "name": p["name"],
        "baseUrl": p["apiHost"].removesuffix("/v1"),
        "apiKey": p["apiKey"],
        "type": "openai",
    }
    b64 = base64.b64encode(json.dumps(cfg).encode("utf-8")).decode("ascii")
    print("cherrystudio://providers/api-keys?v=1&data=" + urllib.parse.quote(b64, safe=""))
PYEOF
      open "$link" || true
      sleep 1
    done
  }

  if [[ "$SKIP_CHERRY" -eq 1 ]]; then
    log_warn "Pomijam wstrzyknięcie CDP do Cherry Studio (--skip-cherry). Manifest gotowy w ~/.omlx/tools/cherry-providers.json."
  else
    configure_cherry_studio
  fi

  # Automatyczna konfiguracja Ghostty (~/.config/ghostty/config + 6-tab launcher gtabs + hook OSC 11 w ~/.zshrc)
  configure_ghostty() {
    local ghostty_cfg_dir="${HOME}/.config/ghostty"
    local src_cfg="${SCRIPT_DIR}/terminals/ghostty.config"
    local src_tabs="${SCRIPT_DIR}/terminals/ghostty-tabs.sh"
    local dst_cfg="${ghostty_cfg_dir}/config"
    local dst_tabs="${ghostty_cfg_dir}/ghostty-tabs.sh"
    local zshrc="${HOME}/.zshrc"

    mkdir -p "$ghostty_cfg_dir"

    if [[ -f "$src_cfg" ]]; then
      if [[ -f "$dst_cfg" ]] && ! cmp -s "$src_cfg" "$dst_cfg"; then
        cp "$dst_cfg" "${dst_cfg}.bak.$(date +%Y%m%d_%H%M%S)"
      fi
      cp "$src_cfg" "$dst_cfg"
      log_ok "Ghostty config zapisany (${dst_cfg})."
    else
      log_warn "Brak szablonu ${src_cfg} — pomijam kopiowanie configu Ghostty."
    fi

    if [[ -f "$src_tabs" ]]; then
      # Podmień ścieżkę domową na aktualne $HOME (przenośność na świeżym Macu)
      sed "s|/Users/wojcio|${HOME}|g" "$src_tabs" > "$dst_tabs"
      chmod +x "$dst_tabs"
      log_ok "Skrypt 6 zakładek Ghostty zapisany (${dst_tabs})."
    fi

    # Idempotentny blok w ~/.zshrc: per-tab tła OSC 11 (GHOSTTY_TAB_BG) + autostart + alias gtabs
    touch "$zshrc"
    if ! grep -q "# >>> terminal-workspace-tabs >>>" "$zshrc"; then
      cat >> "$zshrc" <<EOF

# >>> terminal-workspace-tabs >>>
alias gtabs="${dst_tabs}"

# Ghostty: per-tab background (OSC 11) + one-shot autostart (works both via gtabs and window-save-state)
if [[ "\${TERM_PROGRAM:-}" == "ghostty" && -o interactive && -t 0 && -t 1 && -z "\${GHOSTTY_AUTOSTART_DONE:-}" ]]; then
  export GHOSTTY_AUTOSTART_DONE=1

  if [[ -z "\${GHOSTTY_TAB_BG:-}" && -z "\${GHOSTTY_AUTOSTART_CMD:-}" && -n "\${TTY:-}" ]]; then
    _ghostty_lookup_title() {
      osascript - "\${TTY}" <<'APPLESCRIPT' 2>/dev/null || true
on run argv
    set targetTty to item 1 of argv
    tell application "Ghostty"
        repeat with w in windows
            repeat with t in tabs of w
                repeat with term in terminals of t
                    if (tty of term) is targetTty then
                        return (name of t)
                    end if
                end repeat
            end repeat
        end repeat
    end tell
    return ""
end run
APPLESCRIPT
    }
    _ghostty_tab_title="\$(_ghostty_lookup_title)"
    if [[ -z "\$_ghostty_tab_title" ]]; then
      sleep 0.2
      _ghostty_tab_title="\$(_ghostty_lookup_title)"
    fi
    unset -f _ghostty_lookup_title

    case "\$_ghostty_tab_title" in
      *Mikrus-root*)   GHOSTTY_TAB_BG="#221113" ;;
      *Mikrus-wojcio*) GHOSTTY_TAB_BG="#101f15" ;;
      *Omlx_local_AI*) GHOSTTY_TAB_BG="#0f1d28"; GHOSTTY_AUTOSTART_CMD="agy -c" ;;
      *ComfyUI*)       GHOSTTY_TAB_BG="#112119" ;;
      *Opencode*)      GHOSTTY_TAB_BG="#16181d"; GHOSTTY_AUTOSTART_CMD="opencode" ;;
      *Hermes*)        GHOSTTY_TAB_BG="#1c1812"; GHOSTTY_AUTOSTART_CMD="hermes" ;;
    esac
    unset _ghostty_tab_title
  fi

  if [[ -n "\${GHOSTTY_TAB_BG:-}" ]]; then
    printf '\e]11;%s\a' "\$GHOSTTY_TAB_BG"
  fi

  if [[ -n "\${GHOSTTY_AUTOSTART_CMD:-}" && -z "\${GHOSTTY_NO_AUTOSTART:-}" ]]; then
    _ghostty_cmd="\$GHOSTTY_AUTOSTART_CMD"
    unset GHOSTTY_AUTOSTART_CMD
    eval "\$_ghostty_cmd"
    unset _ghostty_cmd
  fi
fi
# <<< terminal-workspace-tabs <<<
EOF
      log_ok "Dodano hook OSC 11 (GHOSTTY_TAB_BG), autostart oraz alias 'gtabs' do ${zshrc}."
    else
      log_ok "Blok terminal-workspace-tabs już obecny w ${zshrc}."
    fi

    if [[ -x "/Applications/Ghostty.app/Contents/MacOS/ghostty" ]]; then
      if /Applications/Ghostty.app/Contents/MacOS/ghostty +validate-config >/dev/null 2>&1; then
        log_ok "Walidacja konfiguracji Ghostty (+validate-config) przeszła pomyślnie."
      else
        log_warn "Walidacja Ghostty (+validate-config) zgłosiła ostrzeżenie — sprawdź ${dst_cfg}."
      fi
    fi
  }

  if [[ "$SKIP_GHOSTTY" -eq 1 ]]; then
    log_warn "Pomijam konfigurację Ghostty (--skip-ghostty)."
  else
    configure_ghostty
  fi
fi

# ==============================================================================
# KROK 6: Podsumowanie i komendy startowe
# ==============================================================================
log_step "6/6 Gotowe! Podsumowanie nowego środowiska"

cat <<EOF

  Katalog modeli:    ${MODELS_DIR}
  oMLX Server:       /Applications/oMLX.app          → http://127.0.0.1:${OMLX_PORT}/v1 (RAM: ${OMLX_MAX_MEM})
  Splash Engine:     ${SPLASH_BIN}
  SplashControl GUI: /Applications/Splash.app        → http://127.0.0.1:${SPLASH_PORT}/v1 (RAM: ${SPLASH_MAX_MEM}, Looped T=3)
  Hermes Agent:      ~/.hermes/config.yaml           → providers: omlx (:8000) + splash (:8001)
  OpenCode CLI:      ~/.config/opencode/opencode.json → providers: omlx (:8000) + splash_loop (:8001)
  Cherry Studio:     /Applications/Cherry Studio.app  → providers: oMLX (:8000) + Splash (:8001)
  Ghostty Terminal:  /Applications/Ghostty.app        → ~/.config/ghostty/config (Metal, ssh-env, 6 zakładek: gtabs)

  Szybki start:
    1) Uruchom serwer główny:   open -a /Applications/oMLX.app
    2) (Opcjonalnie) Looped T=3: open -a /Applications/Splash.app   lub   ./run-looped-qwen4.sh
    3) GUI do czatu (VLM/PDF):  open -a "/Applications/Cherry Studio.app"
    4) Terminal Ghostty (6 tab): gtabs  (nadaj Ghostty 'Pełny dostęp do dysku' w Ustawieniach macOS)
    5) Hermes (oMLX / Splash):  hermes   lub   hermes --provider splash -m default
    6) OpenCode (Plan→Build):   opencode

EOF
