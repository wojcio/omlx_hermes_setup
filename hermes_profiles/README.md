# Profile Hermes Agent (`Developer` + `research`)

Wersjonowane definicje osobowości (`SOUL.md`), metadanych oraz skryptów pomocniczych dla dwóch profili agentów **Hermes Agent**:

| Profil | Ścieżka docelowa | Rola | Kluczowe pliki |
| :--- | :--- | :--- | :--- |
| **`Developer`** *(default)* | `~/.hermes/` | Agent programistyczny i inżynierski (`Devel`, `./new_project.sh`, `port_registry`, hybryda SQLite WAL + DuckDB, pre-flight TCC, testy, Git Compare-First, bezpieczeństwo tokenów EOS) | [`developer/SOUL.md`](developer/SOUL.md) |
| **`research`** | `~/.hermes/profiles/research/` | Agent badawczo-rozwojowy (R&D, cotygodniowy radar oMLX / Splash / Hermes / OpenCode / HF z bramką kompatybilności `model_type` i `_LORA_CONFLICTS`, audyt bezpieczeństwa `Devel`, radary tematyczne, tryb `READ-ONLY`) | [`research/SOUL.md`](research/SOUL.md), [`research/profile.yaml`](research/profile.yaml), [`research/scripts/audit_devel_security.py`](research/scripts/audit_devel_security.py) |

## Instalacja na nowej lub istniejącej maszynie

```bash
# Podgląd operacji bez zmian na dysku:
./hermes_profiles/install_profiles.sh --dry-run

# Pełna instalacja obu profili + synchronizacja listy modeli oMLX/Splash:
./hermes_profiles/install_profiles.sh

# Instalacja pojedynczego profilu:
./hermes_profiles/install_profiles.sh --only developer
./hermes_profiles/install_profiles.sh --only research
```

Skrypt:
1. Zapisuje kopię zapasową (`.bak-<timestamp>`), jeśli istniejący plik różni się od wersji z repozytorium.
2. Instaluje `SOUL.md` dla profilu domyślnego `Developer` (`chmod 600`) i nadaje nazwę wyświetlaną `Developer`.
3. Tworzy profil `research` (`hermes profile create research`, jeśli jeszcze nie istnieje) oraz instaluje jego `SOUL.md`, `profile.yaml` i skrypt audytu `scripts/audit_devel_security.py`.
4. Synchronizuje definicje providerów i modeli (`omlx`, `splash`) do wszystkich profili przez `./switch-variant.sh --sync-profiles`.

> **Uwaga:** Pliki sekretów (`.env`), historia rozmów (`state.db`), cache oraz indywidualne harmonogramy cron (`cron/jobs.json`) celowo **nie** są trzymane w repozytorium Git — dzięki temu profil jest przenośny i bezpieczny dla publicznego/prywatnego repo.
