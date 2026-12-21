#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# run-looped-qwen4.sh — Uruchamia Looped-Qwen4 (T=3 / T=2) przez Splash 1.8.2-m1.1
# na osobnym porcie 8001 (powyżej portu 8000 serwera oMLX), w 100% offline.
# Domyślnie nasłuchuje wyłącznie na 127.0.0.1 (ZERO ekspozycji w LAN) i auto-dodaje
# --allowed-host dla lokalnego Tailscale IP/MagicDNS (do pracy z `tailscale serve`).
#
# Użycie:
#   ./run-looped-qwen4.sh [official|huihui|uncensored-4bit|43gb] \
#       [--passes 3|2] [--port 8001] [--kv int8|nvfp4] [--max-memory 80G] [--foreground]
#   ./run-looped-qwen4.sh status
#   ./run-looped-qwen4.sh stop
# ==============================================================================

SPLASH_BIN="${SPLASH_BIN:-/opt/homebrew/bin/splash-m1}"
DRAFT_DIR="${HOME}/.lmstudio/models/incoai/Qwen4-35B-A3B-DFlash2"
LOOP_BASE="${HOME}/.lmstudio/models/sliderforthewin/Looped-Qwen4-35B-A3B/mlx"
PID_FILE="/tmp/splash-looped-qwen4.pid"
LOG_FILE="/tmp/splash-looped-qwen4.log"

HOST="127.0.0.1"
PORT=8001
PASSES=3
KV_FORMAT="int8"
MAX_MEMORY="80G"
MAX_CONTEXT="1024K"
MAX_CACHE_DISK="16G"
FOREGROUND=0
VARIANT="uncensored-4bit"
ALLOWED_HOSTS=()

usage() {
  cat <<EOF
Użycie:
  $(basename "$0") [official|huihui|uncensored-4bit|43gb] [opcje]
  $(basename "$0") status
  $(basename "$0") stop

Warianty modeli Qwen4-35B-A3B (wszystkie 1M kontekstu + incoai DFlash2):
  uncensored-4bit  dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp (4-bit Uncensored VLM, ~20 GB RAM) [domyślny]
  official         mlx-community/Qwen4-35B-A3B-oQ8e-mtp (8-bit VLM, ~35 GB RAM)
  huihui           mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp (8-bit Abliterated VLM, ~35 GB RAM)
  43gb             orcarouter/Qwen4-35B-A3B-abliterated-MLX (5/6/8-bit Abliterated text-only, ~26 GB RAM)

Opcje:
  --passes 3|2         Liczba przejść pętli środkowych warstw L12..27 (domyślnie: 3 = 72L)
  --host ADDRESS       Adres nasłuchu (domyślnie: 127.0.0.1; pod Tailscale użyj \`tailscale serve --bg --tcp 8001 tcp://127.0.0.1:8001\`)
  --allowed-host HOST  Dodatkowy dozwolony nagłówek HTTP Host (powtarzalny; Tailscale IP/DNS wykrywane automatycznie)
  --port PORT          Port HTTP (domyślnie: 8001; oMLX używa 8000)
  --kv int8|nvfp4      Format KV cache (domyślnie: int8)
  --max-memory SIZE    Limit pamięci RAM dla Splasha (domyślnie: 80G)
  --max-context SIZE   Okno kontekstu (domyślnie: 1024K)
  --max-cache-disk SZ  Limit SSD prefix cache (domyślnie: 16G)
  --foreground         Uruchom na pierwszym planie zamiast w tle
EOF
}

if [[ "${1:-}" == "status" ]]; then
  if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    PID=$(cat "$PID_FILE")
    echo "✅ Looped-Qwen4 (Splash) działa (PID=$PID, port=$PORT)"
    curl -fsS "http://127.0.0.1:${PORT}/v1/models" 2>/dev/null | head -c 300 || echo "(jeszcze się ładuje — sprawdź $LOG_FILE)"
    echo
  else
    echo "⏹️  Looped-Qwen4 (Splash) nie jest uruchomiony."
    lsof -nP -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null || true
  fi
  exit 0
fi

if [[ "${1:-}" == "stop" ]]; then
  if [[ -f "$PID_FILE" ]]; then
    PID=$(cat "$PID_FILE")
    if kill -0 "$PID" 2>/dev/null; then
      kill "$PID"
      echo "🛑 Zatrzymano Looped-Qwen4 (PID=$PID)."
    fi
    rm -f "$PID_FILE"
  else
    echo "ℹ️  Brak pliku PID ($PID_FILE)."
  fi
  exit 0
fi

if [[ $# -gt 0 && "${1:-}" != --* ]]; then
  case "$1" in
    -h|--help|help) usage; exit 0 ;;
    official|huihui|uncensored-4bit|43gb) VARIANT="$1"; shift ;;
    *) echo "❌ Nieznany wariant: $1"; usage; exit 1 ;;
  esac
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --passes) PASSES="$2"; shift 2 ;;
    --host) HOST="$2"; shift 2 ;;
    --allowed-host) ALLOWED_HOSTS+=("$2"); shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --kv) KV_FORMAT="$2"; shift 2 ;;
    --max-memory) MAX_MEMORY="$2"; shift 2 ;;
    --max-context) MAX_CONTEXT="$2"; shift 2 ;;
    --max-cache-disk) MAX_CACHE_DISK="$2"; shift 2 ;;
    --foreground) FOREGROUND=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "❌ Nieznana opcja: $1"; usage; exit 1 ;;
  esac
done

EXTRA_FLAGS=()
# Auto-wykrywanie Tailscale IPv4 + MagicDNS dla bezpiecznego tunelu `tailscale serve` (bind zostaje 127.0.0.1)
TS_BIN=""
if [[ -x "/usr/local/bin/tailscale" ]]; then
  TS_BIN="/usr/local/bin/tailscale"
elif command -v tailscale >/dev/null 2>&1; then
  TS_BIN="$(command -v tailscale)"
fi
if [[ -n "$TS_BIN" ]]; then
  TS_IP="$("$TS_BIN" ip -4 2>/dev/null | head -n1 || true)"
  TS_DNS="$("$TS_BIN" status --json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print((d.get("Self",{}).get("DNSName") or "").rstrip("."))' 2>/dev/null || true)"
  [[ -n "$TS_IP" ]] && ALLOWED_HOSTS+=("$TS_IP")
  [[ -n "$TS_DNS" ]] && ALLOWED_HOSTS+=("$TS_DNS")
fi
if [[ ${#ALLOWED_HOSTS[@]} -gt 0 ]]; then
  for h in "${ALLOWED_HOSTS[@]}"; do
    EXTRA_FLAGS+=(--allowed-host "$h")
  done
fi
case "$VARIANT" in
  official)
    MODEL_ID="mlx-community/Qwen4-35B-A3B-oQ8e-mtp"
    MODEL_DIR="${HOME}/.lmstudio/models/mlx-community/Qwen4-35B-A3B-oQ8e-mtp"
    ;;
  huihui)
    MODEL_ID="mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp"
    MODEL_DIR="${HOME}/.lmstudio/models/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp"
    ;;
  uncensored-4bit)
    MODEL_ID="dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
    MODEL_DIR="${HOME}/.lmstudio/models/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
    ;;
  43gb)
    MODEL_ID="orcarouter/Qwen4-35B-A3B-abliterated-MLX"
    MODEL_DIR="${HOME}/.lmstudio/models/orcarouter/Qwen4-35B-A3B-abliterated-MLX-43GB"
    EXTRA_FLAGS+=(--language-only)
    ;;
esac

LOOP_DIR="${LOOP_BASE}/default_t${PASSES}"

for req_path in "$SPLASH_BIN" "$MODEL_DIR" "$DRAFT_DIR" "$LOOP_DIR"; do
  if [[ ! -e "$req_path" ]]; then
    echo "❌ Brak wymaganego zasobu: $req_path"
    exit 1
  fi
done

if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "❌ Port $PORT jest już zajęty. Zatrzymaj poprzednią instancję (./run-looped-qwen4.sh stop) albo podaj inny --port."
  exit 1
fi

CMD=(
  "$SPLASH_BIN" serve
  --model-dir "$MODEL_DIR"
  --model "$MODEL_ID"
  --served-model-name default
  --draft-model "$DRAFT_DIR"
  --loop-adapter "$LOOP_DIR"
  --host "$HOST"
  --port "$PORT"
  --offline
  --kv-format "$KV_FORMAT"
  --max-memory "$MAX_MEMORY"
  --max-context "$MAX_CONTEXT"
  --strict-thinking
  --max-cache-disk "$MAX_CACHE_DISK"
  ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"}
)

echo "🚀 Uruchamiam Looped-Qwen4 ($VARIANT · T=$PASSES · KV=$KV_FORMAT · port=$PORT)..."
echo "   Endpoint: http://127.0.0.1:${PORT}/v1"

if [[ "$FOREGROUND" -eq 1 ]]; then
  exec "${CMD[@]}"
else
  nohup "${CMD[@]}" >"$LOG_FILE" 2>&1 &
  echo $! > "$PID_FILE"
  echo "✅ Uruchomiono w tle (PID=$(cat "$PID_FILE"), log: $LOG_FILE)."
  echo "   Sprawdź gotowość: ./run-looped-qwen4.sh status"
  echo "   Zatrzymanie:      ./run-looped-qwen4.sh stop"
fi
