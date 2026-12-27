#!/usr/bin/env bash
# =============================================================================
# Instalator wersjonowanych profili Hermes Agent:
#   - Developer (default)  -> splash / qwen4-huihui-hermes (8-bit)
#   - research             -> splash / qwen4-huihui-hermes (8-bit, R&D READ-ONLY)
#   - ops                  -> splash / qwen4-huihui-hermes (8-bit, DevOps/SysAdmin)
#   - office               -> splash / qwen4-swift-hermes  (8-bit, Dokumenty/OCR/Audio)
#   - assistant            -> splash / qwen4-uncensored-hermes (4-bit Fast, TTS-friendly)
#
# Użycie:
#   ./hermes_profiles/install_profiles.sh [--dry-run] [--skip-sync] [--only developer|research|ops|office|assistant]
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
HERMES_DIR="${HOME}/.hermes"

DRY_RUN=0
SKIP_SYNC=0
ONLY=""

usage() {
  cat <<'EOF'
Użycie: ./hermes_profiles/install_profiles.sh [opcje]

Opcje:
  --dry-run                                        Pokaż planowane operacje bez modyfikacji plików
  --skip-sync                                      Nie uruchamiaj ./switch-variant.sh --sync-profiles na końcu
  --only developer|research|ops|office|assistant   Zainstaluj tylko wybrany profil
  -h, --help                                       Pokaż tę pomoc
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --skip-sync) SKIP_SYNC=1; shift ;;
    --only) ONLY="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "❌ Nieznana opcja: $1" >&2; usage; exit 1 ;;
  esac
done

case "$ONLY" in
  ""|developer|research|ops|office|assistant) ;;
  *) echo "❌ Nieprawidłowa wartość --only: '$ONLY' (dozwolone: developer, research, ops, office, assistant)." >&2; exit 1 ;;
esac

install_file() {
  local src="$1"
  local dst="$2"
  local mode="$3"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] install -m ${mode} '${src}' -> '${dst}'"
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  if [[ -f "$dst" ]] && ! cmp -s "$src" "$dst"; then
    cp -p "$dst" "${dst}.bak-$(date +%Y%m%dT%H%M%S)"
  fi
  cp "$src" "$dst"
  chmod "$mode" "$dst"
  echo "✅ Zainstalowano: ${dst}"
}

set_profile_model() {
  local prof="$1"
  local model_id="$2"
  local cfg_path="${HERMES_DIR}/profiles/${prof}/config.yaml"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] set model.default=${model_id} (provider=splash) in '${cfg_path}'"
    return 0
  fi
  [[ -f "$cfg_path" ]] || return 0
  local py_bin="python3"
  [[ -x "${HERMES_DIR}/hermes-agent/venv/bin/python3" ]] && py_bin="${HERMES_DIR}/hermes-agent/venv/bin/python3"
  "$py_bin" - "$cfg_path" "$model_id" <<'PY' || true
import sys, pathlib, yaml
cfg_p = pathlib.Path(sys.argv[1])
model_id = sys.argv[2]
cfg = yaml.safe_load(cfg_p.read_text(encoding="utf-8")) or {}
cfg.setdefault("model", {})["default"] = model_id
cfg["model"]["provider"] = "splash"
cfg_p.write_text(yaml.safe_dump(cfg, sort_keys=False, allow_unicode=True), encoding="utf-8")
PY
  echo "✅ Ustawiono domyślny model dla '${prof}': splash/${model_id}"
}

install_named_profile() {
  local name="$1"
  local default_model="$2"
  local desc="$3"
  local src_dir="${SCRIPT_DIR}/${name}"
  local dst_dir="${HERMES_DIR}/profiles/${name}"

  echo "=== Profil: ${name} (domyślny model: splash/${default_model}) ==="
  if [[ ! -d "$dst_dir" ]]; then
    if command -v hermes >/dev/null 2>&1; then
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[DRY-RUN] hermes profile create ${name} --clone --description \"${desc}\""
      else
        hermes profile create "$name" --clone --description "$desc" || mkdir -p "$dst_dir"
      fi
    else
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[DRY-RUN] mkdir -p '${dst_dir}'"
      else
        mkdir -p "$dst_dir"
        [[ -f "${HERMES_DIR}/config.yaml" ]] && cp "${HERMES_DIR}/config.yaml" "${dst_dir}/config.yaml"
      fi
    fi
  elif command -v hermes >/dev/null 2>&1 && [[ "$DRY_RUN" -eq 0 ]]; then
    hermes profile describe "$name" --text "$desc" >/dev/null 2>&1 || true
  fi

  install_file "${src_dir}/SOUL.md" "${dst_dir}/SOUL.md" 600
  if [[ -f "${src_dir}/profile.yaml" ]]; then
    install_file "${src_dir}/profile.yaml" "${dst_dir}/profile.yaml" 644
  fi
  if [[ -d "${src_dir}/scripts" ]]; then
    local f
    for f in "${src_dir}/scripts/"*; do
      [[ -f "$f" ]] || continue
      install_file "$f" "${dst_dir}/scripts/$(basename "$f")" 755
    done
  fi
  if [[ -d "${src_dir}/skills" ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DRY-RUN] cp -R '${src_dir}/skills/.' '${dst_dir}/skills/'"
    else
      mkdir -p "${dst_dir}/skills"
      cp -R "${src_dir}/skills/." "${dst_dir}/skills/"
      echo "✅ Skopiowano skille profilu '${name}' do ${dst_dir}/skills/"
    fi
  fi
  set_profile_model "$name" "$default_model"
}

# 1) Profil domyślny: Developer (~/.hermes/SOUL.md)
if [[ -z "$ONLY" || "$ONLY" == "developer" ]]; then
  echo "=== Profil: Developer (default) ==="
  install_file "${SCRIPT_DIR}/developer/SOUL.md" "${HERMES_DIR}/SOUL.md" 600
  if command -v hermes >/dev/null 2>&1; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DRY-RUN] hermes profile rename default Developer"
      echo "[DRY-RUN] hermes profile describe default --text \"...\""
    else
      hermes profile rename default Developer >/dev/null 2>&1 || true
      hermes profile describe default --text "Agent programistyczny i inżynierski (Devel / Mac Studio): kodowanie, refaktoring, testy, Python/Flask, SQLite WAL + DuckDB." >/dev/null 2>&1 || true
    fi
  fi
fi

# 2) Pozostałe 4 profile wyspecjalizowane
if [[ -z "$ONLY" || "$ONLY" == "research" ]]; then
  install_named_profile "research" "qwen4-huihui-hermes" \
    "Agent badawczo-rozwojowy (R&D, tryb READ-ONLY): analiza technologii i modeli MLX/HF, radar oMLX/Splash/Hermes/OpenCode, audyt bezpieczeństwa Devel."
fi

if [[ -z "$ONLY" || "$ONLY" == "ops" ]]; then
  install_named_profile "ops" "qwen4-huihui-hermes" \
    "DevOps i SysAdmin: Mikrus VPS, port_registry, Caddy/domeny, systemd/LaunchAgent, VirtualBox K3s/Podman, backupy move_data, oMLX/Splash/llama-swap."
fi

if [[ -z "$ONLY" || "$ONLY" == "office" ]]; then
  install_named_profile "office" "qwen4-swift-hermes" \
    "Dokumenty, OCR, faktury (IKEA/Huzar), PDF/skany, transkrypcje audio, pisma i notatki Obsidian — zero halucynacji liczb i dat."
fi

if [[ -z "$ONLY" || "$ONLY" == "assistant" ]]; then
  install_named_profile "assistant" "qwen4-uncensored-hermes" \
    "Osobisty asystent TTS-friendly: codzienne pytania, poczta/kalendarz, Obsidian, zakupy (pióra wieczne), kulturalny radar Łodzi — szybki 4-bit Qwen 4 na Splash."
fi

# 3) Synchronizacja definicji modeli oMLX/Splash do wszystkich profili Hermesa
if [[ "$SKIP_SYNC" -eq 0 && -x "${REPO_DIR}/switch-variant.sh" && -f "${HERMES_DIR}/config.yaml" ]]; then
  echo "=== Synchronizacja listy modeli do profili Hermesa ==="
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] ${REPO_DIR}/switch-variant.sh --sync-profiles"
  else
    "${REPO_DIR}/switch-variant.sh" --sync-profiles
  fi
fi

echo ""
echo "🎯 Gotowe! Zweryfikuj poleceniem: hermes profile list"
