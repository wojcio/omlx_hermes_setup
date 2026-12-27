#!/usr/bin/env bash
# =============================================================================
# Instalator wersjonowanych profili Hermes Agent (Developer + research)
# Kopiuje SOUL.md, metadane profile.yaml oraz skrypty pomocnicze na nową lub
# istniejącą maszynę i synchronizuje listę modeli przez switch-variant.sh.
#
# Użycie:
#   ./hermes_profiles/install_profiles.sh [--dry-run] [--skip-sync] [--only developer|research]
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
  --dry-run                Pokaż planowane operacje bez modyfikacji plików
  --skip-sync              Nie uruchamiaj ./switch-variant.sh --sync-profiles na końcu
  --only developer|research  Zainstaluj tylko wybrany profil
  -h, --help               Pokaż tę pomoc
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

if [[ -n "$ONLY" && "$ONLY" != "developer" && "$ONLY" != "research" ]]; then
  echo "❌ Nieprawidłowa wartość --only: '$ONLY' (dozwolone: developer, research)." >&2
  exit 1
fi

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

# 1) Profil domyślny: Developer (~/.hermes/SOUL.md)
if [[ -z "$ONLY" || "$ONLY" == "developer" ]]; then
  echo "=== Profil: Developer (default) ==="
  install_file "${SCRIPT_DIR}/developer/SOUL.md" "${HERMES_DIR}/SOUL.md" 600
  if command -v hermes >/dev/null 2>&1; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DRY-RUN] hermes profile rename default Developer"
    else
      hermes profile rename default Developer >/dev/null 2>&1 || true
    fi
  fi
fi

# 2) Profil badawczo-rozwojowy: research (~/.hermes/profiles/research/)
if [[ -z "$ONLY" || "$ONLY" == "research" ]]; then
  echo "=== Profil: research ==="
  RESEARCH_DIR="${HERMES_DIR}/profiles/research"
  if [[ ! -d "$RESEARCH_DIR" ]]; then
    if command -v hermes >/dev/null 2>&1; then
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[DRY-RUN] hermes profile create research"
      else
        hermes profile create research || mkdir -p "$RESEARCH_DIR"
      fi
    else
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[DRY-RUN] mkdir -p '${RESEARCH_DIR}'"
      else
        mkdir -p "$RESEARCH_DIR"
      fi
    fi
  fi

  install_file "${SCRIPT_DIR}/research/SOUL.md" "${RESEARCH_DIR}/SOUL.md" 600
  if [[ -f "${SCRIPT_DIR}/research/profile.yaml" ]]; then
    install_file "${SCRIPT_DIR}/research/profile.yaml" "${RESEARCH_DIR}/profile.yaml" 644
  fi
  if [[ -f "${SCRIPT_DIR}/research/scripts/audit_devel_security.py" ]]; then
    install_file "${SCRIPT_DIR}/research/scripts/audit_devel_security.py" "${RESEARCH_DIR}/scripts/audit_devel_security.py" 755
  fi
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
