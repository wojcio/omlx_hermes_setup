#!/usr/bin/env bash
# ==============================================================================
# ai_krystian_m1ultra64gb.sh
# Dedykowany instalator i konfigurator lokalnego AI dla Mac Studio M1 Ultra 64GB
# (stanowisko grafika / projektanta):
#   1. Audyt sprzętu (Apple Silicon, 64 GB RAM, wolne miejsce SSD)
#   2. Instalacja Homebrew (jeśli brak) + Cherry Studio (GUI)
#   3. Instalacja oMLX.app (najnowszy release z obsługą Qwen4 + DFlash2)
#   4. Pobranie z Hugging Face:
#        - dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp (~34 GB, VLM 4-bit)
#        - RadixArk/Qwen4-35B-A3B-Dflash2            (~0.79 GB, drafter)
#        - opcjonalnie (--with-ocr): mlx-community/GLM-OCR-8bit (~1.51 GB)
#   5. Wdrożenie konfiguracji oMLX zoptymalizowanej pod M1 Ultra 64 GB
#   6. Start oMLX + weryfikacja /v1/models + live smoke-test odpowiedzi
#   7. Automatyczna konfiguracja Cherry Studio (provider oMLX + domyślny model)
# ==============================================================================

set -euo pipefail

# --- Konfiguracja domyślna ---
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  SCRIPT_DIR="$(pwd)"
fi
MODEL_BASE_DIR="${HOME}/.lmstudio/models"
OMLX_DIR="${HOME}/.omlx"
OMLX_HOST="127.0.0.1"
OMLX_PORT="8000"
OMLX_API_KEY="omlx-local"

MAIN_MODEL_REPO="dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
MAIN_MODEL_ID="Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
DFLASH_REPO="RadixArk/Qwen4-35B-A3B-Dflash2"
OCR_MODEL_REPO="mlx-community/GLM-OCR-8bit"
OCR_MODEL_ID="GLM-OCR-8bit"

PLE_OFFLOAD="false"
WITH_OCR="false"
SKIP_DOWNLOAD="false"
SKIP_SMOKE_TEST="false"
SKIP_CHERRY_CONFIG="false"
REINSTALL_APPS="false"

# --- Kolory ---
BOLD="\033[1m"
GREEN="\033[32m"
YELLOW="\033[33m"
RED="\033[31m"
CYAN="\033[36m"
RESET="\033[0m"

log_step() { printf "\n${BOLD}${CYAN}==> %s${RESET}\n" "$*"; }
log_ok()   { printf "${GREEN}[OK]${RESET} %s\n" "$*"; }
log_warn() { printf "${YELLOW}[UWAGA]${RESET} %s\n" "$*"; }
log_err()  { printf "${RED}[BŁĄD]${RESET} %s\n" "$*" >&2; }

usage() {
  cat <<'EOF'
Użycie: ./ai_krystian_m1ultra64gb.sh [opcje]

Opcje:
  --ple-offload       Włącza qwen4_ple_ssd_offload=true (~12-14 GB RAM zamiast ~34.8 GB;
                      zalecane przy bardzo ciężkich projektach Blender / After Effects / PSD)
  --with-ocr          Dodatkowo pobiera lekki model OCR: mlx-community/GLM-OCR-8bit (~1.5 GB)
  --skip-download     Pomija pobieranie modeli z Hugging Face (użyj przy rekonfiguracji)
  --skip-smoke-test   Pomija testowe zapytanie do modelu po uruchomieniu oMLX
  --skip-cherry       Pomija automatyczną konfigurację Cherry Studio
  --reinstall         Wymusza ponowne pobranie/instalację oMLX.app i Cherry Studio
  -h, --help          Wyświetla tę pomoc
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ple-offload)       PLE_OFFLOAD="true"; shift ;;
    --with-ocr)          WITH_OCR="true"; shift ;;
    --skip-download)     SKIP_DOWNLOAD="true"; shift ;;
    --skip-smoke-test)   SKIP_SMOKE_TEST="true"; shift ;;
    --skip-cherry)       SKIP_CHERRY_CONFIG="true"; shift ;;
    --reinstall)         REINSTALL_APPS="true"; shift ;;
    -h|--help)           usage; exit 0 ;;
    *)                   log_err "Nieznana opcja: $1"; usage; exit 1 ;;
  esac
done

# Upewnij się, że Homebrew (Apple Silicon) jest w PATH
if [[ -x "/opt/homebrew/bin/brew" ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

# ==============================================================================
# KROK 1: Audyt sprzętu (M1 Ultra / 64 GB RAM / Apple Silicon / SSD)
# ==============================================================================
log_step "1/7 Audyt sprzętu i wymagań (Mac Studio M1 Ultra 64 GB)"

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  log_err "Wymagany Mac z Apple Silicon (arm64). Wykryto: $ARCH"
  exit 1
fi

CPU_BRAND="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
MEM_BYTES="$(sysctl -n hw.memsize)"
MEM_GB=$(( MEM_BYTES / 1024 / 1024 / 1024 ))
MACOS_VER="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VER%%.*}"
FREE_GB="$(df -g "$HOME" | awk 'NR==2 {print $4}')"

log_ok "CPU: ${CPU_BRAND} (${ARCH}) | macOS ${MACOS_VER}"
log_ok "Pamięć RAM: ${MEM_GB} GB | Wolne miejsce na SSD: ${FREE_GB} GB"

if (( MEM_GB < 60 )); then
  log_warn "Wykryto ${MEM_GB} GB RAM (<64 GB). Włączam automatycznie tryb oszczędny (--ple-offload=true)."
  PLE_OFFLOAD="true"
fi

if [[ "$SKIP_DOWNLOAD" == "false" ]] && (( FREE_GB < 45 )); then
  log_err "Za mało wolnego miejsca na dysku (${FREE_GB} GB). Potrzeba minimum ~45 GB na Qwen4 + DFlash2 + cache."
  exit 1
fi

if [[ "$PLE_OFFLOAD" == "true" ]]; then
  log_ok "Tryb pamięci Qwen4: OSZCZĘDNY (qwen4_ple_ssd_offload=true → ~12-14 GB RAM, ~50 GB zapasu na Adobe/Blender)"
else
  log_ok "Tryb pamięci Qwen4: PEŁNA PRĘDKOŚĆ (qwen4_ple_ssd_offload=false → ~34.8 GB RAM, ~29 GB zapasu na macOS/Figma)"
fi

# ==============================================================================
# KROK 2: Homebrew + Cherry Studio
# ==============================================================================
log_step "2/7 Instalacja Homebrew i Cherry Studio"

if ! command -v brew >/dev/null 2>&1; then
  log_warn "Brak Homebrew — instaluję Homebrew (może poprosić o hasło administratora)..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  if [[ -x "/opt/homebrew/bin/brew" ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
fi
log_ok "Homebrew dostępny: $(brew --version | head -n1)"

if [[ -d "/Applications/Cherry Studio.app" && "$REINSTALL_APPS" == "false" ]]; then
  log_ok "Cherry Studio jest już zainstalowane (/Applications/Cherry Studio.app)."
else
  log_ok "Instaluję Cherry Studio przez Homebrew Cask..."
  if [[ "$REINSTALL_APPS" == "true" ]]; then
    brew reinstall --cask cherry-studio
  else
    brew install --cask cherry-studio
  fi
  xattr -dr com.apple.quarantine "/Applications/Cherry Studio.app" 2>/dev/null || true
  log_ok "Cherry Studio zainstalowane."
fi

# ==============================================================================
# KROK 3: Instalacja oMLX.app (najnowszy release z obsługą Qwen4 + DFlash2)
# ==============================================================================
log_step "3/7 Instalacja silnika oMLX.app"

install_omlx_app() {
  local tmp_dir dmg_url dmg_file mount_point
  tmp_dir="$(mktemp -d)"

  # Pobieramy najnowsze wydanie (łącznie z prerelease >= 0.8.6rc1 pod Qwen4 + DFlash2)
  dmg_url="$(python3 - "$MACOS_MAJOR" <<'PYEOF'
import json, sys, urllib.request

macos_major = sys.argv[1]
req = urllib.request.Request(
    "https://api.github.com/repos/jundot/omlx/releases?per_page=15",
    headers={"User-Agent": "omlx-installer", "Accept": "application/vnd.github+json"},
)
try:
    with urllib.request.urlopen(req, timeout=20) as resp:
        releases = json.loads(resp.read().decode("utf-8"))
except Exception:
    sys.exit(0)

# Preferuj najnowszy release (w tym rc) zawierający .dmg pasujący do wersji macOS
for rel in releases:
    if rel.get("draft"):
        continue
    assets = [a for a in rel.get("assets", []) if a.get("name", "").endswith(".dmg")]
    if not assets:
        continue
    # 1) Dopasowanie dokładne po numerze macOS (np. macos15 / macos26)
    for a in assets:
        if f"macos{macos_major}" in a["name"].lower():
            print(a["browser_download_url"])
            sys.exit(0)
    # 2) Fallback na dowolny arm64 / uniwersalny DMG z najnowszego wydania
    for a in assets:
        name = a["name"].lower()
        if "intel" not in name and "x86" not in name:
            print(a["browser_download_url"])
            sys.exit(0)
PYEOF
  )"

  if [[ -n "$dmg_url" ]]; then
    dmg_file="${tmp_dir}/oMLX.dmg"
    log_ok "Pobieram oMLX DMG: ${dmg_url}"
    curl -fL --progress-bar "$dmg_url" -o "$dmg_file"

    mount_point="${tmp_dir}/mnt"
    mkdir -p "$mount_point"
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
  log_warn "Nie udało się pobrać pliku .dmg z GitHub Releases — próbuję instalacji przez Homebrew..."
  brew tap jundot/omlx https://github.com/jundot/omlx
  brew install jundot/omlx/omlx
}

if [[ -d "/Applications/oMLX.app" && "$REINSTALL_APPS" == "false" ]]; then
  OMLX_VER="$(defaults read /Applications/oMLX.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo 'nieznana')"
  log_ok "oMLX.app już zainstalowane (wersja: ${OMLX_VER})."
else
  install_omlx_app
fi

# ==============================================================================
# KROK 4: Pobieranie modeli z Hugging Face
# ==============================================================================
log_step "4/7 Pobieranie modeli z Hugging Face do ${MODEL_BASE_DIR}"

mkdir -p "$MODEL_BASE_DIR"

ensure_hf_cli() {
  if command -v hf >/dev/null 2>&1; then
    echo "hf"
    return 0
  fi
  if command -v huggingface-cli >/dev/null 2>&1; then
    echo "huggingface-cli"
    return 0
  fi
  local venv_dir="${OMLX_DIR}/tools/hf-venv"
  if [[ -x "${venv_dir}/bin/hf" ]]; then
    echo "${venv_dir}/bin/hf"
    return 0
  fi
  log_ok "Tworzę lekkie środowisko do szybkiego pobierania modeli (huggingface_hub[hf_xet])..."
  mkdir -p "${OMLX_DIR}/tools"
  python3 -m venv "$venv_dir"
  "${venv_dir}/bin/pip" install --quiet --upgrade pip
  "${venv_dir}/bin/pip" install --quiet "huggingface_hub[hf_xet]"
  if [[ -x "${venv_dir}/bin/hf" ]]; then
    echo "${venv_dir}/bin/hf"
  else
    echo "${venv_dir}/bin/huggingface-cli"
  fi
}

download_hf_repo() {
  local repo="$1"
  local target_dir="${MODEL_BASE_DIR}/${repo}"
  local hf_bin="$2"
  mkdir -p "$(dirname "$target_dir")"
  log_ok "Pobieram (z wznawianiem): ${repo} → ${target_dir}"
  "$hf_bin" download "$repo" --local-dir "$target_dir"
}

if [[ "$SKIP_DOWNLOAD" == "true" ]]; then
  log_warn "Pomijam pobieranie modeli (--skip-download)."
else
  HF_BIN="$(ensure_hf_cli)"
  download_hf_repo "$MAIN_MODEL_REPO" "$HF_BIN"
  download_hf_repo "$DFLASH_REPO" "$HF_BIN"
  if [[ "$WITH_OCR" == "true" ]]; then
    download_hf_repo "$OCR_MODEL_REPO" "$HF_BIN"
  fi
  log_ok "Wszystkie wybrane modele pobrane."
fi

# ==============================================================================
# KROK 5: Wdrożenie dedykowanej konfiguracji oMLX dla M1 Ultra 64 GB
# ==============================================================================
log_step "5/7 Zapis konfiguracji oMLX dla Mac Studio M1 Ultra 64 GB"

mkdir -p "$OMLX_DIR"
TS="$(date +%Y%m%d_%H%M%S)"
[[ -f "${OMLX_DIR}/settings.json" ]] && cp "${OMLX_DIR}/settings.json" "${OMLX_DIR}/settings.json.bak.${TS}"
[[ -f "${OMLX_DIR}/model_settings.json" ]] && cp "${OMLX_DIR}/model_settings.json" "${OMLX_DIR}/model_settings.json.bak.${TS}"

if [[ -f "${SCRIPT_DIR}/settings.template.json" ]]; then
  sed "s|__HOME__|${HOME}|g" "${SCRIPT_DIR}/settings.template.json" > "${OMLX_DIR}/settings.json"
else
  # Fallback gdy skrypt jest uruchamiany samodzielnie poza katalogiem repo
  cat <<EOF > "${OMLX_DIR}/settings.json"
{
  "version": "1.0",
  "server": {
    "host": "${OMLX_HOST}",
    "port": ${OMLX_PORT},
    "log_level": "info",
    "cors_origins": ["*"],
    "server_aliases": ["localhost", "127.0.0.1"],
    "sse_keepalive_mode": "chunk",
    "auto_start_on_launch": true,
    "burst_decode_mode": "balanced",
    "preserve_mid_system_cache": true,
    "distributed_inference_enabled": false,
    "max_audio_upload_size": "50MB",
    "max_image_upload_size": "50MB",
    "max_request_body_size": "256MB",
    "max_image_side_length": 2048,
    "gpu_keep_warm_interval": 0.5,
    "gpu_keep_warm_idle_window": 300.0
  },
  "model": {
    "model_dirs": ["${MODEL_BASE_DIR}"],
    "model_dir": "${MODEL_BASE_DIR}",
    "model_fallback": false,
    "hide_helper_models": true
  },
  "memory": {
    "prefill_memory_guard": true,
    "memory_guard_tier": "custom",
    "memory_guard_custom_ceiling_gb": 44.0,
    "soft_threshold": 0.85,
    "hard_threshold": 0.95,
    "prefill_safe_zone_ratio": 0.8,
    "prefill_min_chunk_tokens": 32
  },
  "scheduler": {
    "max_concurrent_requests": 4,
    "embedding_batch_size": 16,
    "chunked_prefill": false,
    "prefill_priority": "context",
    "concurrent_priority": "balanced",
    "decode_fairness": true
  },
  "cache": {
    "enabled": true,
    "hot_cache_only": false,
    "gdn_ssd_split_enabled": false,
    "gdn_snapshot_storage": "embedded",
    "gdn_ssd_pending_max_size": "512MB",
    "gdn_sidecar_precision": "fp32",
    "ssd_cache_dir": null,
    "ssd_cache_max_size": "30GB",
    "hot_cache_max_size": "0",
    "hot_cache_write_through": false,
    "ane_compile_cache": false,
    "initial_cache_blocks": 128
  },
  "auth": {
    "api_key": "${OMLX_API_KEY}",
    "secret_key": "omlx-local-secret",
    "skip_api_key_verification": true,
    "allow_unauthenticated_inference": true,
    "sub_keys": []
  },
  "sampling": {
    "max_context_window": 131072,
    "max_context_window_policy": null,
    "max_tokens": 16384,
    "temperature": 0.7,
    "top_p": 0.95,
    "top_k": 20,
    "repetition_penalty": 1.05
  },
  "logging": {
    "log_dir": null,
    "retention_days": 7
  },
  "idle_timeout": {
    "idle_timeout_seconds": 600
  }
}
EOF
fi

if [[ -f "${SCRIPT_DIR}/model_settings.template.json" ]]; then
  sed -e "s|__HOME__|${HOME}|g" -e "s|__PLE_OFFLOAD__|${PLE_OFFLOAD}|g" \
    "${SCRIPT_DIR}/model_settings.template.json" > "${OMLX_DIR}/model_settings.json"
else
  cat <<EOF > "${OMLX_DIR}/model_settings.json"
{
  "version": 3,
  "models": {
    "${MAIN_MODEL_ID}": {
      "max_context_window": 131072,
      "max_tokens": 16384,
      "temperature": 0.7,
      "top_p": 0.95,
      "top_k": 20,
      "repetition_penalty": 1.05,
      "min_p": 0.01,
      "presence_penalty": 0.0,
      "force_sampling": false,
      "chat_template_kwargs": { "enable_thinking": true },
      "forced_ct_kwargs": ["enable_thinking"],
      "model_type_override": "vlm",
      "enable_thinking": true,
      "qwen4_ple_ssd_offload": ${PLE_OFFLOAD},
      "activation_fp16_enabled": true,
      "thinking_budget_enabled": false,
      "thinking_budget_tokens": 16384,
      "turboquant_kv_enabled": true,
      "turboquant_kv_scheme": "turboquant",
      "turboquant_kv_bits": 8.0,
      "turboquant_skip_last": true,
      "dflash_enabled": true,
      "mtp_enabled": false,
      "vlm_mtp_enabled": false,
      "is_pinned": false,
      "is_default": true,
      "is_hidden": false,
      "is_favorite": true,
      "trust_remote_code": true,
      "dflash_draft_model": "${MODEL_BASE_DIR}/${DFLASH_REPO}",
      "display_name": "Qwen4-35B-A3B-Uncensored-oQ4e-mtp (Qwen 4 VLM · 4-bit · DFlash2 · M1 Ultra 64GB)"
    }
  }
}
EOF
fi

# Walidacja składni wygenerowanych plików JSON
python3 -m json.tool "${OMLX_DIR}/settings.json" >/dev/null
python3 -m json.tool "${OMLX_DIR}/model_settings.json" >/dev/null
log_ok "Zweryfikowano poprawność ~/.omlx/settings.json i ~/.omlx/model_settings.json"

# ==============================================================================
# KROK 6: Start oMLX i testy konfiguracji na żywo
# ==============================================================================
log_step "6/7 Uruchamianie oMLX i test konfiguracji na żywo"

if [[ -d "/Applications/oMLX.app" ]]; then
  pkill -x "oMLX" 2>/dev/null || true
  sleep 1
  open -a "/Applications/oMLX.app"
elif command -v omlx >/dev/null 2>&1; then
  omlx restart || omlx start
fi

log_ok "Czekam na gotowość serwera http://${OMLX_HOST}:${OMLX_PORT}/v1/models..."
OMLX_READY="false"
for _ in $(seq 1 45); do
  if curl -fsS "http://${OMLX_HOST}:${OMLX_PORT}/v1/models" >/dev/null 2>&1; then
    OMLX_READY="true"
    break
  fi
  sleep 1
done

if [[ "$OMLX_READY" != "true" ]]; then
  log_err "Serwer oMLX nie odpowiedział na porcie ${OMLX_PORT} w ciągu 45s. Sprawdź ikonę oMLX w pasku menu."
  exit 1
fi

MODELS_JSON="$(curl -fsS "http://${OMLX_HOST}:${OMLX_PORT}/v1/models")"
if echo "$MODELS_JSON" | grep -q "$MAIN_MODEL_ID"; then
  log_ok "Model ${MAIN_MODEL_ID} jest poprawnie wykryty przez oMLX!"
else
  log_warn "Model ${MAIN_MODEL_ID} nie pojawił się jeszcze na /v1/models (sprawdź katalog ${MODEL_BASE_DIR}/${MAIN_MODEL_REPO})."
fi

if [[ "$SKIP_SMOKE_TEST" == "false" ]] && echo "$MODELS_JSON" | grep -q "$MAIN_MODEL_ID"; then
  log_ok "Uruchamiam live smoke-test Qwen4 (pierwsze ładowanie z SSD może potrwać ~15-30s)..."
  python3 - "$OMLX_HOST" "$OMLX_PORT" "$OMLX_API_KEY" "$MAIN_MODEL_ID" <<'PYEOF'
import json, sys, time, urllib.request

host, port, key, model = sys.argv[1:5]
payload = json.dumps({
    "model": model,
    "messages": [{"role": "user", "content": "Odpowiedz krótko po polsku: czy działasz poprawnie na Mac Studio M1 Ultra?"}],
    "max_tokens": 96,
    "temperature": 0.2,
}).encode("utf-8")

req = urllib.request.Request(
    f"http://{host}:{port}/v1/chat/completions",
    data=payload,
    headers={"Content-Type": "application/json", "Authorization": f"Bearer {key}"},
)
t0 = time.time()
with urllib.request.urlopen(req, timeout=180) as resp:
    data = json.loads(resp.read().decode("utf-8"))
dt = time.time() - t0
msg = data["choices"][0]["message"].get("content", "").strip()
usage = data.get("usage", {})
comp_toks = usage.get("completion_tokens", 0)
tps = (comp_toks / dt) if dt > 0 and comp_toks else 0.0
print(f"[OK] Smoke-test PASS w {dt:.1f}s ({comp_toks} tok., śr. całkowita {tps:.1f} tok/s wliczając ładowanie)")
print(f"     Odpowiedź: {msg[:180]}")
PYEOF
else
  log_warn "Pominięto live smoke-test."
fi

# ==============================================================================
# KROK 7: Automatyczna konfiguracja Cherry Studio (provider oMLX + domyślny model)
# ==============================================================================
log_step "7/7 Konfiguracja Cherry Studio (provider oMLX + domyślny model ${MAIN_MODEL_ID})"

configure_cherry_studio() {
  local cherry_bin="/Applications/Cherry Studio.app/Contents/MacOS/Cherry Studio"
  local cdp_port=9229

  if [[ ! -x "$cherry_bin" ]]; then
    log_warn "Nie znaleziono pliku binarnego Cherry Studio pod: ${cherry_bin}"
    return 1
  fi

  # Zamykamy ewentualną uruchomioną instancję przed wstrzyknięciem konfiguracji
  pkill -f "Cherry Studio" 2>/dev/null || true
  sleep 2

  # Uruchamiamy na chwilę z lokalnym CDP, aby bezpiecznie zapisać localStorage['persist:cherry-studio']
  "$cherry_bin" --remote-debugging-port="${cdp_port}" >/dev/null 2>&1 &
  local cherry_pid=$!

  local cdp_ok="false"
  if python3 - "$cdp_port" "$OMLX_HOST" "$OMLX_PORT" "$OMLX_API_KEY" "$MAIN_MODEL_ID" "$WITH_OCR" "$OCR_MODEL_ID" <<'PYEOF'
import base64, hashlib, json, os, socket, struct, sys, time, urllib.parse, urllib.request

port = int(sys.argv[1])
host, omlx_port, api_key, main_model, with_ocr, ocr_model = sys.argv[2:8]

# 1. Czekaj na listę targetów CDP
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

# Minimalny klient WebSocket RFC 6455 (czysty stdlib Python)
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
    data = text.encode("utf-8")
    mask = os.urandom(4)
    header = bytearray([0x81])
    n = len(data)
    if n < 126:
        header.append(0x80 | n)
    elif n < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack("!Q", n))
    header.extend(mask)
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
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

# Czekaj aż Redux persist zapisze początkowy stan w localStorage
for _ in range(25):
    ready = cdp_eval("Boolean(localStorage.getItem('persist:cherry-studio'))", 1)
    if ready:
        break
    time.sleep(0.5)

models_list = [
    {
        "id": main_model,
        "provider": "omlx",
        "name": "Qwen4 35B-A3B VLM (Local)",
        "group": "Qwen4 Local",
        "type": ["vision", "reasoning"],
    }
]
if with_ocr == "true":
    models_list.append({
        "id": ocr_model,
        "provider": "omlx",
        "name": "GLM-OCR 8-bit (Fast OCR)",
        "group": "OCR Local",
        "type": ["vision"],
    })

provider_obj = {
    "id": "omlx",
    "type": "openai",
    "name": "oMLX (Local Mac Studio)",
    "apiKey": api_key,
    "apiHost": f"http://{host}:{omlx_port}/v1",
    "models": models_list,
    "isSystem": False,
    "enabled": True,
}
default_model_obj = models_list[0]

js_patch = f"""
(() => {{
  const raw = localStorage.getItem('persist:cherry-studio');
  if (!raw) return 'NO_STATE';
  const state = JSON.parse(raw);
  const llm = JSON.parse(state.llm || '{{}}');
  const provider = {json.dumps(provider_obj)};
  const defaultModel = {json.dumps(default_model_obj)};

  const providers = Array.isArray(llm.providers) ? llm.providers : [];
  const idx = providers.findIndex(p => p.id === provider.id);
  if (idx >= 0) {{
    providers[idx] = {{ ...providers[idx], ...provider }};
  }} else {{
    providers.unshift(provider);
  }}
  llm.providers = providers;
  llm.defaultModel = defaultModel;
  llm.quickModel = defaultModel;
  llm.topicNamingModel = defaultModel;
  llm.translateModel = defaultModel;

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
    cdp_ok="true"
  fi

  # Zamykamy instancję debugową i uruchamiamy normalne Cherry Studio
  kill "$cherry_pid" 2>/dev/null || true
  pkill -f "Cherry Studio" 2>/dev/null || true
  sleep 2

  if [[ "$cdp_ok" == "true" ]]; then
    log_ok "Cherry Studio skonfigurowane automatycznie: provider 'oMLX (Local Mac Studio)' + domyślny model '${MAIN_MODEL_ID}'!"
    open -a "/Applications/Cherry Studio.app"
    return 0
  fi

  # Fallback: oficjalny deeplink cherrystudio://providers/api-keys
  log_warn "Automatyczny zapis CDP niedostępny w tej wersji Cherry Studio — używam 1-klikowego deeplinka cherrystudio://..."
  local deeplink
  deeplink="$(python3 - "$OMLX_HOST" "$OMLX_PORT" "$OMLX_API_KEY" <<'PYEOF'
import base64, json, sys, urllib.parse
host, port, key = sys.argv[1:4]
cfg = {
    "id": "omlx",
    "name": "oMLX (Local Mac Studio)",
    "baseUrl": f"http://{host}:{port}",
    "apiKey": key,
    "type": "openai",
}
b64 = base64.b64encode(json.dumps(cfg).encode("utf-8")).decode("ascii")
print("cherrystudio://providers/api-keys?v=1&data=" + urllib.parse.quote(b64, safe=""))
PYEOF
  )"
  open -a "/Applications/Cherry Studio.app"
  sleep 3
  open "$deeplink" || true
  log_warn "Potwierdź okno importu w Cherry Studio i ustaw domyślny model: ${MAIN_MODEL_ID}"
  return 0
}

if [[ "$SKIP_CHERRY_CONFIG" == "true" ]]; then
  log_warn "Pominięto konfigurację Cherry Studio (--skip-cherry)."
else
  configure_cherry_studio
fi

# ==============================================================================
# Podsumowanie
# ==============================================================================
printf "\n${BOLD}${GREEN}========================================================================${RESET}\n"
printf "${BOLD}${GREEN}  GOTOWE! Środowisko AI dla Mac Studio M1 Ultra 64 GB jest gotowe.${RESET}\n"
printf "${BOLD}${GREEN}========================================================================${RESET}\n"
cat <<EOF
  • Silnik MLX:       oMLX (pasek menu macOS) → http://${OMLX_HOST}:${OMLX_PORT}
  • Aplikacja GUI:    Cherry Studio (otwarta)
  • Model główny:     ${MAIN_MODEL_ID} (VLM + DFlash2, okno 128k)
  • Sufit RAM oMLX:   44 GB | Auto-zwolnienie RAM po bezczynności: 10 min
  • Tryb PLE offload: ${PLE_OFFLOAD} (aby zmienić, uruchom ponownie z/bez --ple-offload --skip-download)
  • Dane providera:   API Host: http://${OMLX_HOST}:${OMLX_PORT}/v1 | API Key: ${OMLX_API_KEY}

Wskazówka dla grafika:
  Możesz bezpośrednio przeciągać zrzuty ekranu, makiety UI, projekty i PDF-y
  do okna czatu w Cherry Studio — Qwen4 natywnie obsługuje wizję (VLM).
EOF
