#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HERMES_DIR="$HOME/.hermes"
OMLX_DIR="$HOME/.omlx"

# ==============================================================================
# 1. Wczytanie zmiennych środowiskowych z pliku .env
# ==============================================================================
ENV_FILE="$DIR/.env"
if [ -f "$ENV_FILE" ]; then
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
elif [ -f "$HERMES_DIR/.env" ]; then
    set -a
    # shellcheck disable=SC1090
    source "$HERMES_DIR/.env"
    set +a
fi

OMLX_IP="${OMLX_IP:-100.123.37.101}"
OMLX_PORT="${OMLX_PORT:-8000}"
SPLASH_PORT="${SPLASH_PORT:-8001}"
SPLASH_SWAP_PORT="${SPLASH_SWAP_PORT:-8002}"
OMLX_API_KEY="${OMLX_API_KEY:-}"

# ==============================================================================
# 2. Parsowanie argumentów wywołania
# ==============================================================================
VARIANT=""
MODE_OVERRIDE=""
SYNC_ONLY=0

for arg in "$@"; do
    case "$arg" in
        1) VARIANT="1" ;;
        2) VARIANT="2" ;;
        --remote) MODE_OVERRIDE="remote" ;;
        --local) MODE_OVERRIDE="local" ;;
        --sync-profiles) SYNC_ONLY=1 ;;
        -h|--help)
            echo "Uzycie: ./switch-variant.sh [1|2] [--local|--remote] | --sync-profiles"
            echo ""
            echo "Warianty:"
            echo "  1               - Wariant 1: Dynamiczny kompresor sesji (zero-swap, kompresor = model sesji)"
            echo "  2               - Wariant 2: Dedykowany kompresor Qwen 27B (przypiety obok modelu glownego)"
            echo "  --sync-profiles - Synchronizuje wylacznie definicje modeli (omlx, splash, splash_gui)"
            echo "                    z profilu default (~/.hermes/config.yaml) do wszystkich profili agentow"
            echo "                    w ~/.hermes/profiles/*/config.yaml (bez zmiany wariantu oMLX)"
            echo ""
            echo "Opcje hosta oMLX:"
            echo "  --local   Wymuszenie polaczenia lokalnego (127.0.0.1:8000)"
            echo "  --remote  Wymuszenie polaczenia zdalnego z adresem z pliku .env (domyslnie 100.123.37.101)"
            echo "            (Gdy oMLX nie jest zainstalowany lokalnie, tryb --remote wlacza sie automatycznie)"
            exit 0
            ;;
        *)
            echo "❌ Nieznany parametr: $arg"
            echo "Uzycie: ./switch-variant.sh [1|2] [--local|--remote] | --sync-profiles"
            exit 1
            ;;
    esac
done

# ==============================================================================
# 2b. Synchronizacja providerow modeli (omlx, splash, splash_gui) do wszystkich
#     profili agentow Hermesa (~/.hermes/profiles/*/config.yaml) z profilu default
# ==============================================================================
sync_hermes_profiles() {
    local SRC_DEFAULT="$HERMES_DIR/config.yaml"
    local PROFILES_ROOT="$HERMES_DIR/profiles"

    if [ ! -f "$SRC_DEFAULT" ]; then
        echo "⚠️  Brak pliku zrodlowego $SRC_DEFAULT — pomijam synchronizacje profili."
        return 0
    fi
    if [ ! -d "$PROFILES_ROOT" ]; then
        return 0
    fi

    local PY_BIN="python3"
    if ! "$PY_BIN" -c "import yaml" >/dev/null 2>&1; then
        local HERMES_PY
        HERMES_PY=$(ls -1 "$HERMES_DIR"/tools/*/bin/python3 2>/dev/null | head -n 1 || true)
        if [ -n "$HERMES_PY" ] && "$HERMES_PY" -c "import yaml" >/dev/null 2>&1; then
            PY_BIN="$HERMES_PY"
        else
            echo "⚠️  Brak modulu PyYAML (yaml) — pomijam synchronizacje ~/.hermes/profiles/*/config.yaml."
            return 0
        fi
    fi

    "$PY_BIN" - "$SRC_DEFAULT" "$PROFILES_ROOT" <<'PY'
import copy, json, pathlib, shutil, sys, yaml

src_path = pathlib.Path(sys.argv[1])
profiles_root = pathlib.Path(sys.argv[2])
MANAGED_PROVIDERS = ("omlx", "splash", "splash_gui")

src_data = yaml.safe_load(src_path.read_text(encoding="utf-8")) or {}
src_providers = src_data.get("providers") or {}

synced = 0
for prof_dir in sorted(profiles_root.iterdir()):
    if not prof_dir.is_dir():
        continue
    cfg_path = prof_dir / "config.yaml"
    if not cfg_path.exists():
        continue

    dst_data = yaml.safe_load(cfg_path.read_text(encoding="utf-8")) or {}
    dst_providers = dst_data.setdefault("providers", {})

    # Kopia zapasowa przed synchronizacja (pojedynczy plik .bak-pre-sync)
    shutil.copy2(cfg_path, prof_dir / "config.yaml.bak-pre-sync")

    counts = []
    for pname in MANAGED_PROVIDERS:
        if pname not in src_providers:
            continue
        new_block = copy.deepcopy(src_providers[pname])
        old_block = dst_providers.get(pname) or {}
        old_key = old_block.get("api_key")
        # Zachowaj indywidualny, nie-placeholderowy api_key z profilu (np. klucz oMLX)
        if old_key and str(old_key) not in ("local", "") and not str(old_key).startswith("YOUR_"):
            new_block["api_key"] = old_key
        dst_providers[pname] = new_block
        counts.append(f"{pname}={len((new_block.get('models') or {}))}")

    # Dopasuj model.base_url do aktualnego hosta (local vs remote) jesli profil uzywa omlx/splash/splash_gui
    m_block = dst_data.get("model") or {}
    active_prov = m_block.get("provider")
    if active_prov in MANAGED_PROVIDERS and active_prov in dst_providers:
        target_url = (dst_providers[active_prov] or {}).get("base_url")
        if target_url:
            m_block["base_url"] = target_url
        # Jesli profil mial jeszcze splash + default (stary uklad :8001), przelacz na domyslny model z nowego splasha
        if active_prov == "splash" and m_block.get("default") == "default":
            def_m = (dst_providers["splash"] or {}).get("default_model")
            if def_m:
                m_block["default"] = def_m
        dst_data["model"] = m_block

    cfg_path.write_text(
        yaml.safe_dump(dst_data, sort_keys=False, allow_unicode=True, width=1000),
        encoding="utf-8",
    )

    # Wyczysc przestarzaly cache listy modeli dla omlx/splash (:8000/:8001/:8002)
    cache_path = prof_dir / "provider_models_cache.json"
    if cache_path.exists():
        try:
            cdata = json.loads(cache_path.read_text(encoding="utf-8"))
            new_cdata = {
                k: v for k, v in cdata.items()
                if not any(p in k for p in (":8000/", ":8001/", ":8002/"))
            }
            if len(new_cdata) != len(cdata):
                cache_path.write_text(json.dumps(new_cdata, ensure_ascii=False), encoding="utf-8")
        except Exception:
            pass

    synced += 1
    print(f"🔄 Zsynchronizowano profil Hermesa '{prof_dir.name}': {', '.join(counts)}")

if synced == 0:
    print("ℹ️  Brak dodatkowych profili agentow w ~/.hermes/profiles/ do synchronizacji.")
PY
}

if [ "$SYNC_ONLY" -eq 1 ]; then
    echo "============================================================"
    echo "  Synchronizacja modeli oMLX / Splash do profili Hermesa    "
    echo "============================================================"
    sync_hermes_profiles
    echo "✅ Synchronizacja profili zakonczona!"
    exit 0
fi

if [ -z "$VARIANT" ]; then
    echo "❌ Blad: Nie wybrano wariantu (1 lub 2)."
    echo "Uzycie: ./switch-variant.sh [1|2] [--local|--remote] | --sync-profiles"
    exit 1
fi

# ==============================================================================
# 3. Wykrywanie lokalnej instalacji oMLX
# ==============================================================================
is_omlx_installed() {
    if command -v omlx >/dev/null 2>&1; then
        return 0
    fi
    if [ -d "/Applications/oMLX.app" ]; then
        return 0
    fi
    if [ -x "$HOME/.omlx/bin/omlx" ]; then
        return 0
    fi
    return 1
}

if [ "$MODE_OVERRIDE" == "remote" ] || [ "${OMLX_MODE}" == "remote" ] || [ "${FORCE_OMLX_REMOTE:-0}" == "1" ]; then
    IS_LOCAL=0
elif [ "$MODE_OVERRIDE" == "local" ] || [ "${OMLX_MODE}" == "local" ]; then
    IS_LOCAL=1
elif is_omlx_installed; then
    IS_LOCAL=1
else
    IS_LOCAL=0
fi

# ==============================================================================
# 4. Aplikacja konfiguracji wybranego wariantu
# ==============================================================================
if [ "$VARIANT" == "1" ]; then
    echo "============================================================"
    echo "  Przelaczanie na WARIANT 1 (Dynamiczny Kompresor Sesji)  "
    echo "  - Glowny model: Qwen3.8-Flash-Next-oQ5e-mtp (256k, SSD) "
    echo "  - Kompresor:    Dynamiczny (zawsze model aktywny w sesji)"
    echo "  - Watchdog:     Aktywny (1 model w RAM, limit 186 GB)   "
    echo "============================================================"
    SRC_CONFIG="$DIR/config.variant1-single-model.yaml"
    SRC_SETTINGS="$DIR/model_settings.variant1-single-model.json"
elif [ "$VARIANT" == "2" ]; then
    echo "============================================================"
    echo "  Przelaczanie na WARIANT 2 (Dual-Model / Dedykowany 27B)  "
    echo "  - Glowny model: Qwen3.8-Flash-Next-oQ5e-mtp (256k, SSD) "
    echo "  - Kompresor:    Qwen3.8-27B-Uncensored-MLX-SPLASH (256k, 15GB, Splash)"
    echo "  - Watchdog:     Qwen 27B Splash przypiety (is_pinned: true)"
    echo "============================================================"
    SRC_CONFIG="$DIR/config.variant2-dual-model.yaml"
    SRC_SETTINGS="$DIR/model_settings.variant2-dual-model.json"
fi

cp "$SRC_SETTINGS" "$DIR/model_settings.json"

mkdir -p "$HERMES_DIR"

if [ "$IS_LOCAL" -eq 1 ]; then
    echo "🖥️  Host oMLX: LOKALNY (127.0.0.1:8000)"
    cp "$SRC_CONFIG" "$DIR/config.yaml"
    cp "$DIR/config.yaml" "$HERMES_DIR/config.yaml"

    mkdir -p "$OMLX_DIR"
    cp "$DIR/model_settings.json" "$OMLX_DIR/model_settings.json"
    cp "$DIR/model_profiles.json" "$OMLX_DIR/model_profiles.json"
    # Synchronizuj settings.json zachowujac lokalne auth.api_key / auth.secret_key (nie trzymamy sekretow w repo)
    python3 - "$DIR/settings.json" "$OMLX_DIR/settings.json" "${OMLX_API_KEY:-}" <<'PY'
import json, pathlib, sys
src_p, dst_p, env_key = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
src = json.loads(src_p.read_text())
dst_auth = {}
if dst_p.exists():
    try:
        dst_auth = json.loads(dst_p.read_text()).get("auth", {}) or {}
    except Exception:
        dst_auth = {}
src_auth = src.setdefault("auth", {})
if dst_auth.get("api_key") and not str(dst_auth["api_key"]).startswith("YOUR_"):
    src_auth["api_key"] = dst_auth["api_key"]
elif env_key and not env_key.startswith("YOUR_"):
    src_auth["api_key"] = env_key
if dst_auth.get("secret_key") and not str(dst_auth["secret_key"]).startswith("YOUR_"):
    src_auth["secret_key"] = dst_auth["secret_key"]
dst_p.write_text(json.dumps(src, indent=2, ensure_ascii=False) + "\n")
PY

    sync_hermes_profiles
    echo "✅ Wariant $VARIANT zostal aktywowany w trybie LOKALNYM (127.0.0.1:8000)!"
else
    TARGET_BASE_URL="http://${OMLX_IP}:${OMLX_PORT}/v1"
    TARGET_SPLASH_URL="http://${OMLX_IP}:${SPLASH_PORT}/v1"
    TARGET_SPLASH_SWAP_URL="http://${OMLX_IP}:${SPLASH_SWAP_PORT}/v1"
    echo "🌐  Host oMLX: ZDALNY (${TARGET_BASE_URL}) · Splash Swap (${TARGET_SPLASH_SWAP_URL}) · Splash GUI (${TARGET_SPLASH_URL})"
    echo "    (zrodlo IP: plik .env; prywatny serwer wlasciciela repozytorium lub wlasny host)"

    # Podmiana adresu 127.0.0.1 na zdalny IP z pliku .env (oMLX :8000, Splash GUI :8001 i llama-swap :8002)
    sed -e "s|http://127.0.0.1:8000/v1|${TARGET_BASE_URL}|g" \
        -e "s|http://127.0.0.1:8001/v1|${TARGET_SPLASH_URL}|g" \
        -e "s|http://127.0.0.1:8002/v1|${TARGET_SPLASH_SWAP_URL}|g" "$SRC_CONFIG" > "$DIR/config.yaml"
    cp "$DIR/config.yaml" "$HERMES_DIR/config.yaml"

    # Zapewnienie klucza OMLX_API_KEY w ~/.hermes/.env
    if [ -n "$OMLX_API_KEY" ]; then
        if [ ! -f "$HERMES_DIR/.env" ]; then
            echo "OMLX_API_KEY=${OMLX_API_KEY}" > "$HERMES_DIR/.env"
        elif ! grep -q "^OMLX_API_KEY=" "$HERMES_DIR/.env"; then
            echo "OMLX_API_KEY=${OMLX_API_KEY}" >> "$HERMES_DIR/.env"
        fi
    fi

    sync_hermes_profiles
    echo "ℹ️  Pominieto konfiguracje lokalnego ~/.omlx/ (serwer oMLX dziala zdalnie pod ${OMLX_IP})."
    echo "✅ Wariant $VARIANT zostal aktywowany w trybie ZDALNYM dla Hermesa (${TARGET_BASE_URL})!"
fi
