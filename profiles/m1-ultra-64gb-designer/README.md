# Profil AI: Mac Studio M1 Ultra (64 GB RAM) — Stanowisko Grafika / Projektanta

Dedykowany, samowystarczalny pakiet instalacyjny lokalnego AI (100% offline po pobraniu modelu) oparty o silnik **oMLX** (pasek menu macOS) oraz natywną aplikację GUI **Cherry Studio** z domyślnym modelem wizyjnym **Qwen4**.

---

## Szybka instalacja (1 komenda w Terminalu)

### Bezpośrednio z GitHuba (bez klonowania repozytorium)

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/wojcio/omlx_hermes_setup/main/profiles/m1-ultra-64gb-designer/ai_krystian_m1ultra64gb.sh)
```

*(Z dodatkowymi flagami, np. tryb oszczędzania RAM `--ple-offload` lub OCR `--with-ocr`:)*

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/wojcio/omlx_hermes_setup/main/profiles/m1-ultra-64gb-designer/ai_krystian_m1ultra64gb.sh) --ple-offload
```

### Lokalnie z katalogu repo

```bash
chmod +x ai_krystian_m1ultra64gb.sh
./ai_krystian_m1ultra64gb.sh
```

> **Tip:** Skrypt jest samowystarczalny — możesz skopiować na docelowego Maca cały ten katalog **albo sam pojedynczy plik `ai_krystian_m1ultra64gb.sh`**.

### Opcjonalne flagi

| Flaga | Działanie |
| :--- | :--- |
| *(brak)* | Tryb domyślny: **pełna prędkość** (`~34.8 GB` RAM w użyciu, `~29 GB` wolne na macOS/Figmę/Illustratora) |
| `--ple-offload` | Tryb **oszczędzania RAM** (`qwen4_ple_ssd_offload: true` → **`~12–14 GB` RAM**, zostawia ~50 GB na ciężkie PSD / Blender / After Effects) |
| `--with-ocr` | Dodatkowo pobiera ultralekki model OCR **`mlx-community/GLM-OCR-8bit`** (`1.51 GB` RAM, `221 tok/s`) |
| `--skip-download` | Pomija pobieranie z Hugging Face (przydatne do szybkiej zmiany trybu RAM, np. `./ai_krystian_m1ultra64gb.sh --ple-offload --skip-download`) |
| `--skip-smoke-test` | Pomija testowe zapytanie do modelu na końcu instalacji |
| `--reinstall` | Wymusza ponowną instalację `oMLX.app` i `Cherry Studio` |

---

## Co dokładnie instaluje i konfiguruje skrypt?

1. **Audyt sprzętu:** weryfikuje Apple Silicon (`arm64`), 64 GB RAM i wolne miejsce na dysku SSD (wymagane min. ~45 GB).
2. **Cherry Studio (`/Applications/Cherry Studio.app`):** instalacja przez Homebrew Cask (`brew install --cask cherry-studio`).
3. **oMLX (`/Applications/oMLX.app`):** pobranie najnowszego wydania `.dmg` z obsługą `Qwen4` + `DFlash2` (`>= 0.8.6rc1`), instalacja i zdjęcie kwarantanny macOS.
4. **Pobranie modeli z Hugging Face** do `~/.lmstudio/models/` (wznawialne, z akceleracją `hf_xet`):
   - [`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp) (~34 GB, VLM — widzi obrazy, makiety UI, zrzuty ekranu, PDF)
   - [`RadixArk/Qwen4-35B-A3B-Dflash2`](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2) (~0.79 GB, drafter spekulatywny 2.5–3.6× przyspieszenia)
5. **Konfiguracja oMLX pod 64 GB RAM (`~/.omlx/settings.json` i `~/.omlx/model_settings.json`):**
   - Sufit pamięci Metal: **`44.0 GB`** (chroni aplikacje Adobe przed swapowaniem),
   - Auto-zwolnienie RAM po bezczynności: **`600s` (10 minut)** — po powrocie do pracy w PSD/Blenderze model sam zwalnia pamięć,
   - Okno kontekstu: **`131 072` (128k)** z kompresją **8-bit TurboQuant KV** (~1.5 GB KV cache),
   - Limit SSD cache: **`30 GB`**, rozdzielczość wejściowa obrazów: **`2048 px`**,
   - Nasłuch wyłącznie lokalnie: `127.0.0.1:8000`.
6. **Testy na żywo:** start `oMLX`, sprawdzenie `/v1/models` oraz live smoke-test generowania odpowiedzi przez API.
7. **Automatyczna konfiguracja Cherry Studio:** dodaje providera **`oMLX (Local Mac Studio)`** (`http://127.0.0.1:8000/v1`, klucz `omlx-local`) i ustawia **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** jako domyślny model (z automatycznym fallbackiem na 1-klikowy deeplink `cherrystudio://`).
