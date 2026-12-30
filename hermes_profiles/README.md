# Profile Hermes Agent (`Developer`, `research`, `ops`, `office`, `office-pl`, `assistant`)

Wersjonowane definicje osobowości (`SOUL.md`), metadanych (`profile.yaml`), skryptów pomocniczych oraz dedykowanych skilli dla wszystkich **6 profili agentów Hermes Agent**:

| Profil | Alias CLI | Domyślny model | Reasoning / Narzędzia | Rola | Pliki w repo |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`Developer`** *(default)* | `hermes` | `splash/qwen4-huihui-hermes` *(8-bit, zero-swap)* | `medium` · pełny dostęp | Programowanie, refaktoring, testy, Python/Flask, hybryda SQLite WAL + DuckDB, standard `Devel` | [`developer/SOUL.md`](developer/SOUL.md) |
| **`research`** | `research` | `splash/qwen4-huihui-hermes` *(8-bit, zero-swap)* | `medium` · bez `computer_use`, `image_gen`, `code_execution` · przycięte skille kreatywne | R&D, analiza technologii i modeli MLX/HF, radar stacku, audyt bezpieczeństwa `Devel` (tryb `READ-ONLY`) | [`research/SOUL.md`](research/SOUL.md), [`research/profile.yaml`](research/profile.yaml), [`research/scripts/audit_devel_security.py`](research/scripts/audit_devel_security.py) |
| **`ops`** | `ops` | `splash/qwen4-huihui-hermes` *(8-bit, zero-swap)* | `medium` · bez `computer_use`, `image_gen` · przycięte skille kreatywne | DevOps / SysAdmin: Mikrus VPS, `port_registry`, Caddy/domeny, `systemd`/`LaunchAgent`, VirtualBox K3s/Podman, backupy `move_data.sh`, `oMLX`/`Splash`/`llama-swap` | [`ops/SOUL.md`](ops/SOUL.md), [`ops/profile.yaml`](ops/profile.yaml) |
| **`office`** | `office` | `omlx/Muse-Glimmer-1.5-30B-oQ6e` *(6-bit Tree DFlash `:8000`, równolegle obok Splasha)* | `medium` · bez `computer_use`, `image_gen` · przycięte skille kreatywne | Dokumenty, faktury (IKEA/Huzar), OCR PDF/skanów, transkrypcje audio, pisma i Obsidian — zero halucynacji liczb/dat, kontrola `netto + VAT = brutto` | [`office/SOUL.md`](office/SOUL.md), [`office/profile.yaml`](office/profile.yaml) |
| **`Office.pl`** *(`office-pl`)* | `office-pl` | `splash/nemochonk-nano-95b` *(95B-A7B oQ4e + DFlash2, VLM 1M, `splash_128g_med`)* | `medium` (`--thinking-token-budget 4096`) · bez `computer_use`, `image_gen` · przycięte skille kreatywne | Polski agent biurowy i dokumentowy: faktury VAT, kontrola rachunkowa, czysty JSON/tabele, analiza skanów VLM i zwięzła polska korespondencja | [`office-pl/SOUL.md`](office-pl/SOUL.md), [`office-pl/profile.yaml`](office-pl/profile.yaml) |
| **`assistant`** | `assistant` | `splash/qwen4-huihui-hermes` *(8-bit, zero-swap)* | `low` *(szybki TTS)* · bez `computer_use`, `code_execution` | Osobisty asystent **TTS-friendly**: codzienne pytania, poczta/kalendarz, Obsidian, ceny/zakupy (pióra wieczne Vinted/OLX), kulturalny radar Łodzi | [`assistant/SOUL.md`](assistant/SOUL.md), [`assistant/profile.yaml`](assistant/profile.yaml), [`assistant/skills/research/lodz-kulturalny-radar/`](assistant/skills/research/lodz-kulturalny-radar/) |

## Instalacja na nowej lub istniejącej maszynie

```bash
# Podgląd operacji bez zmian na dysku:
./hermes_profiles/install_profiles.sh --dry-run

# Pełna instalacja wszystkich 6 profili + synchronizacja listy modeli oMLX/Splash:
./hermes_profiles/install_profiles.sh

# Instalacja pojedynczego profilu:
./hermes_profiles/install_profiles.sh --only ops
./hermes_profiles/install_profiles.sh --only office
./hermes_profiles/install_profiles.sh --only office-pl
./hermes_profiles/install_profiles.sh --only assistant
```

Skrypt:
1. Zapisuje kopię zapasową (`.bak-<timestamp>`), jeśli istniejący plik różni się od wersji z repozytorium.
2. Instaluje `SOUL.md` dla profilu domyślnego `Developer` (`chmod 600`) i ustawia nazwę wyświetlaną `Developer`.
3. Tworzy brakujące profile (`research`, `ops`, `office`, `office-pl`, `assistant`) przez `hermes profile create <nazwa> --clone`, wgrywa ich `SOUL.md`, `profile.yaml`, skrypty i skille oraz ustawia dobrany domyślny model.
4. Synchronizuje definicje providerów i modeli (`omlx`, `splash`, `splash_gui`) do wszystkich profili przez `./switch-variant.sh --sync-profiles`.

> **Uwaga:** Pliki sekretów (`.env`), historia rozmów (`state.db`), cache oraz indywidualne harmonogramy cron (`cron/jobs.json`) celowo **nie** są trzymane w repozytorium Git — dzięki temu konfiguracja jest bezpieczna i przenośna.
