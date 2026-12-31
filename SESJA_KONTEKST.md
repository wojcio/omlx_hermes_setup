# 🧠 Kontekst Sesji Projektowej: oMLX & Hermes Setup

> [!NOTE]
> **Dokument archiwalny (sierpień–listopad 2026):** Ten plik zachowuje pierwotną historię budowy projektu (era `Qwen3.5-122B` i pierwszych 15 modeli). Aktualny stan stosu (`oMLX 0.8.10.dev2`, `Splash M1 1.9.3-m1`, `llama-swap v287`, **6 profili Hermesa**, `Qwen4`, `NemoChonk-Nano`, `Muse-Glimmer`) znajdziesz w [`README.md`](README.md), [`konfiguracja-modeli.md`](konfiguracja-modeli.md) oraz [`GEMINI.md`](GEMINI.md).

**Data sesji:** 30–31 sierpnia 2026  
**Lokalizacja projektu:** `/Users/wojcio/Desktop/omlx_hermes_config`  
**Zdalne repozytorium:** [https://github.com/wojcio/omlx_hermes_setup.git](https://github.com/wojcio/omlx_hermes_setup.git)  
**Środowisko:** macOS Apple Silicon (Mac Studio M2 Ultra, 192 GB Unified Memory), oMLX Server, Hermes Agent.

---

## 🎯 1. Cel i Zakres Prac w Tej Sesji

1. **Kalibracja okien kontekstu i parametrów samplingu:**
   - Przeanalizowano wszystkie 15 modeli LLM/VLM zainstalowanych lokalnie w `/Users/wojcio/.lmstudio/models`.
   - Odblokowano pełny natywny kontekst **262 144 tokenów (256k)** dla modelu głównego `Qwen3.5-122B-A10B-MLX-9bit` (wcześniej był sztucznie ograniczony do 70k).
   - Skalibrowano parametry samplingu: `temperature`, `top_p`, `top_k`, `repetition_penalty`, `min_p`, `presence_penalty` per model.

2. **Analiza i weryfikacja Watchdoga oMLX:**
   - Zidentyfikowano skrypt i usługę `launchd` pilnującą zasady *"at most ONE model loaded in memory at a time"*.
   - Zweryfikowano odporność na długie generowanie (>180s) – potwierdzono brak ryzyka przedwczesnego wyładowania aktywnego modelu dzięki regule `len(loaded) <= 1`, aktualizacji `last_access` oraz blokadom `in_use lease` w silniku oMLX.
   - Utworzono dokumentację projektu w Obsidianie: `Gemini/Projekty/Watchdog-oMLX.md`.

3. **Diagnoza i naprawa problemów z kompresją kontekstu w Hermesie:**
   - Na podstawie analizy logów `~/.hermes/logs/agent.log` zdiagnozowano 3 przyczyny uznawania modelu za nieaktywny podczas kompresji przy dużym kontekście (~175k tokenów):
     1. Zbyt krótki timeout bezczynności (`context_timeout_seconds: 120s`) przy długim prefillu modelu 122B.
     2. Wykrywanie okna kompresora jako 50k tokenów (poniżej wymaganego przez Hermesa progu 64k).
     3. Awaryjne próby routingu do OpenRoutera kończące się błędami 402 (brak środków) i 400 (przekroczenie 32k okna).
   - Zwiększono timeouty kompresji (`context_timeout_seconds: 300s`, `context_total_ceiling_seconds: 1200s`, `auxiliary.compression.timeout: 360s`) i skierowano kompresję na stałe do lokalnego oMLX z oknem 256k.

4. **Architektura dwóch wariantów wykonawczych:**
   - **Wariant 1 (Domyślny / Zero-Swap Monolith):** `Qwen3.5-122B` jako model główny i kompresor (0s opóźnienia przełączania).
   - **Wariant 2 (Dual-Model Resident):** `Qwen3.5-122B` jako główny + `Qwen3.8-27B-Uncensored-MLX` (~15 GB w RAM, `is_pinned: true`) jako szybki, lekki kompresor.
   - Stworzono skrypt bash [`switch-variant.sh`](switch-variant.sh) do automatycznego przełączania wariantów.

5. **Audyt i Kalibracja Parametrów Agentowych (Optymalizacje Jakości i Bezpieczeństwa):**
   - **Korekta `presence_penalty: 0.0`:** Usunięto omyłkowo skopiowaną wartość `1.05` z repetition penalty. Agresywna kara presence penalty wypychała model ze stałych struktur JSON/XML, degradując wywołania narzędzi.
   - **Budżet rozumowania (`thinking_budget_tokens: 32768` / `thinking_budget_enabled: false`):** Odblokowano pełny budżet myślenia, zapobiegając ucinaniu planowania w złożonych, wieloetapowych zadaniach agentowych.
   - **Guardrails pętli narzędzi (`hard_stop_enabled: true`):** Włączono twardy stop zapobiegający nieskończonemu zapętleniu agenta na błędach narzędzi.
   - **Migawki plików (`checkpoints.enabled: true`):** Włączono mechanizm automatycznych snapshotów plików przed mutacjami.
   - **Bezpieczeństwo (`command_allowlist: []`, `allow_lazy_installs: false`):** Usunięto niebezpieczne wyjątki z allowlisty oraz zablokowano samowolne instalacje pakietów w tle.
   - **Trwałość sesji i terminala (`lifetime_seconds: 1800`, `sessions.auto_prune: true`):** Wydłużono czas życia powłoki do 30 min oraz włączono bezpieczne czyszczenie sesji po 90 dniach.

6. **Mapowanie Repozytoriów Hugging Face dla Wszystkich Modeli:**
   - Zidentyfikowano źródłowe repozytoria i organizacje na Hugging Face dla wszystkich 15 modeli lokalnych z `~/.lmstudio/models`.
   - Zintegrowano bezpośrednie linki w tabeli zbiorczej oraz dodano dedykowaną sekcję wykazu repozytoriów w `konfiguracja-modeli.md` i zaktualizowano `README.md`.

7. **Rozwiązanie Problemu Kompresora (Dynamiczny Model Sesji / Zero-Swap):**
   - Zdiagnozowano przyczynę ciągłego wymuszania modelu `Qwen3.5-122B`: demon w tle `com.hermes.omlx-compression-sync` co 60s nadpisywał `auxiliary.compression.model`.
   - Wyłączono i usunięto demona `com.hermes.omlx-compression-sync`.
   - W Wariancie 1 skonfigurowano `auxiliary.compression.provider: auto` i `model: ""` – dzięki temu Hermes natywnie i dynamicznie kompresuje kontekst za pomocą modelu aktualnie aktywnego w danej sesji (0s swap latency, zero przeładowań dla każdego z 15 modeli).

---

## 🗂️ 2. Struktura Plików w Repozytorium

| Plik | Opis i Przeznaczenie |
| :--- | :--- |
| **`config.yaml`** | Aktywna konfiguracja Hermes Agenta (`~/.hermes/config.yaml`). |
| **`config.variant1-single-model.yaml`** | Wzorzec konfiguracji Hermesa dla Wariantu 1 (Zero-Swap). |
| **`config.variant2-dual-model.yaml`** | Wzorzec konfiguracji Hermesa dla Wariantu 2 (Dual-Model 27B). |
| **`model_settings.json`** | Aktywny rejestr modeli oMLX (`~/.omlx/model_settings.json`). |
| **`model_settings.variant1-single-model.json`** | Ustawienia oMLX dla Wariantu 1. |
| **`model_settings.variant2-dual-model.json`** | Ustawienia oMLX dla Wariantu 2 (`Qwen 27B` z `is_pinned: true`). |
| **`model_profiles.json`** | Profile oMLX (`work`, `turbo`, `setup`) z pełnym 256k oknem i TurboQuant KV 8-bit (`~/.omlx/model_profiles.json`). |
| **`settings.json`** | Globalne parametry serwera oMLX i sampling domyślny (`~/.omlx/settings.json`). |
| **`switch-variant.sh`** | Skrypt CLI do przełączania wariantów (`./switch-variant.sh 1` lub `2`). |
| **`move_from_SSD_to_HDD.sh`** | Skrypt CLI audytu użycia i bezpiecznej migracji nieużywanych modeli z SSD na zewnętrzny HDD Seagate. |
| **`move_from_SSD_to_HDD.py`** | Silnik pythonowy audytu (analiza logów oMLX, SQLite Hermesa, transfer rsync/chunked, symlinki, API reload). |
| **`konfiguracja-modeli.md`** | Pełna dokumentacja techniczna 15 modeli, tabel parametrów i wariantów. |
| **`README.md`** | Główne wprowadzenie do repozytorium GitHub. |
| **`SESJA_KONTEKST.md`** | Ten plik – zachowanie pełnego kontekstu wiedzy i decyzji sesji. |

---

## ⚙️ 3. Zależności i Ścieżki Systemowe

- **Hermes Agent Config:** `/Users/wojcio/.hermes/config.yaml`
- **Hermes Agent Logs:** `/Users/wojcio/.hermes/logs/agent.log`, `/Users/wojcio/.hermes/logs/errors.log`
- **oMLX App & Server:** `/Applications/oMLX.app`, binarka `/Applications/oMLX.app/Contents/MacOS/oMLX`
- **oMLX Config Directory:** `/Users/wojcio/.omlx/` (`settings.json`, `model_settings.json`, `model_profiles.json`)
- **Modele LLM/MLX:** `/Users/wojcio/.lmstudio/models/`
- **Watchdog Skrypt:** `/Users/wojcio/.hermes/scripts/omlx-single-model-guard.py`
- **Watchdog Launchd Plist:** `/Users/wojcio/Library/LaunchAgents/com.hermes.omlx-single-model-guard.plist`
- **Watchdog Log:** `/Users/wojcio/.omlx/logs/single-model-guard.log`
- **Obsidian Vault (Gemini):** `/Users/wojcio/Library/Mobile Documents/iCloud~md~obsidian/Documents/Gemini/`
  - Notatka projektu: `Gemini/Projekty/Watchdog-oMLX.md`
  - Indeks główny: `Gemini/00-INDEX.md`

---

## 🤖 4. Wskazówki dla Asystenta AI (Dla Kolejnych Sesji)

1. **Praca w katalogu projektu:** Wszelkie zmiany w konfiguracji Hermes/oMLX należy wprowadzać w `/Users/wojcio/Desktop/omlx_hermes_config` i synchronizować skryptem `./switch-variant.sh [1|2]` do katalogów domowych `~/.hermes` i `~/.omlx`.
2. **Git Workflow:** Po edycji plików zawsze wykonuj commit i push do `https://github.com/wojcio/omlx_hermes_setup.git`.
3. **Pamięć o Watchdogu:** Jeśli dodajesz nowy model pomocniczy do współistnienia w RAM obok modelu 122B, pamiętaj o ustawieniu `"is_pinned": true` w `model_settings.json`, aby demon `com.hermes.omlx-single-model-guard` go nie wyładował.
4. **Duży kontekst (256k):** Modele Qwen3.5/3.8 mają pełne okno 262 144 tokenów. Przy operacjach na kontekście >100k tokenów prefill zajmuje do kilkudziesięciu sekund – timeouty w `compression` muszą wynosić minimum 300s.

---

## 🆕 5. Aktualizacja: Rozszerzenie Bazy do 18 Modeli (Wrzesień 2026)

W sesji wrześniowej zidentyfikowano i włączono do konfiguracji oMLX oraz Hermes Agenta 3 nowe modele zrzucone lokalnie do `~/.lmstudio/models`:
1. **`Qwen3.8-Flash-Next-oQ5e-mtp` (`GBP-DE`)**:
   - Format `oQ5e` (Optimum Quantized 5-bit z iMatrix) z akceleracją Multi-Token Prediction (MTP).
   - Pełne okno kontekstu: 262 144 tokenów (256k), max output: 32 768.
   - Architektura Qwen 4 Exp, wysoka wydajność i jakość.
2. **`Qwen3.8-27B-FP16_huzar_v1` (`huzar`)**:
   - Lokalny fine-tune bazy wiedzy Huzar na pełnych wagach FP16 (~27 GB RAM).
   - Pełne okno kontekstu 256k z odblokowanym myśleniem (`enable_thinking: true`).
3. **`Bielik-11B-v3.0-Huzar-MLX-8bit-v1` (`huzar`)**:
   - Lokalny fine-tune bazy wiedzy Huzar na polskim modelu Bielik 11B (LLaMA architecture).
   - Natywne okno 32 768 tokenów (32k), max output: 8 192.

Wszystkie parametry zostały wprowadzone do obu wariantów (`variant1-single-model`, `variant2-dual-model`), zsynchronizowane za pomocą `./switch-variant.sh 1` i zweryfikowane w aktywnym serwerze oMLX oraz CLI Hermesa (`hermes config get providers.omlx.models`).

4. **Wykrywanie oMLX i obsługa zdalnego serwera (`.env` / Tailscale VPN):**
   - Skrypt `switch-variant.sh` wzbogacono o automatyczną detekcję lokalnej obecności oMLX (`omlx` w PATH, `/Applications/oMLX.app`, `~/.omlx/bin/omlx`).
   - Gdy oMLX nie jest obecny lokalnie (lub gdy przekazano flagę `--remote`), skrypt automatycznie przełącza konfigurację Hermesa (`model.base_url`, `providers.omlx.base_url`, `compression.base_url`) na adres zdalny zdefiniowany w `.env` (domyślnie `100.123.37.101:8000` – prywatny serwer właściciela repozytorium via Tailscale VPN).
   - Pomijane jest wtedy kopiowanie konfiguracji do `~/.omlx/`, a klucz `OMLX_API_KEY` jest automatycznie zapewniany w `~/.hermes/.env`.
   - Utworzono pliki `.env` oraz `.env.example` z odpowiednim komentarzem informacyjnym dla innych użytkowników repozytorium.

---

## 🔍 4. Rozszerzenie Bazy o Modele Wizyjne OCR (Wrzesień 2026)

Do ekosystemu dołączono dwa wyspecjalizowane modele typu **VLM (Vision-Language Model)** dedykowane zaawansowanemu OCR dokumentów, faktur i tabel, rozszerzając zestaw z 18 do **20 modeli**:

1. **`olmOCR-2-7B-1025-8bit` (`mlx-community` / `allenai`)**:
   - Model multimodalny bazujący na architekturze `qwen2_5_vl` (`Qwen2_5_VLForConditionalGeneration`).
   - Zoptymalizowany przez AllenAI do precyzyjnej transkrypcji skomplikowanych dokumentów PDF, tabel, wielokolumnowych układów i wzorów matematycznych bezpośrednio do Markdowna.
   - Kontekst: **128 000 tokenów (128k)**, limit wyjściowy: **8 192 tokenów**.
   - Sampling OCR: `temperature: 0.2`, `top_p: 0.90`, `top_k: 20`, `repetition_penalty: 1.05`, `model_type_override: "vlm"`.
   - Waga modelu: kwantyzacja MLX 8-bit (~8.8 GB).

2. **`Unlimited-OCR-8bit` (`mlx-community` / `baidu`)**:
   - Model multimodalny `unlimited-ocr` (`UnlimitedOCRForCausalLM`) bazujący na szkielecie DeepSeek-V2 MoE z autorskim enkoderem wizyjnym `DeepEncoder` (tiling/downsampling 2D).
   - Umożliwia przetwarzanie dokumentów o dowolnej rozdzielczości bez ograniczeń rozmiaru siatki pikseli, wyspecjalizowany w odczycie faktur, paragonów, etykiet i drobnego druku.
   - Kontekst: **32 768 tokenów (32k)**, limit wyjściowy: **8 192 tokenów**.
   - Sampling OCR: `temperature: 0.2`, `top_p: 0.90`, `top_k: 20`, `repetition_penalty: 1.05`, `model_type_override: "vlm"`, `trust_remote_code: true`.
   - Waga modelu: kwantyzacja MLX 8-bit (~3.7 GB).

Obydwa modele zostały skonfigurowane w `model_settings.json` (warianty 1 i 2) jako `vlm` oraz zarejestrowane w Hermesie w `providers.omlx.models` z flagą `supports_vision: true`. Dodatkowo oznaczono model `UI-Venus-1.5-30B-A3B-qx86-hi-mlx` jako `supports_vision: true`.

---

## 🚀 5. Aktualizacja: Włączenie DeepSeek-V4-Flash-0731-MXFP4-MLX (Październik 2026)

Do rejestru oMLX i konfiguracji Hermes Agenta dołączono flagowy model MoE, rozszerzając bazę z 20 do **21 modeli**:

1. **`DeepSeek-V4-Flash-0731-MXFP4-MLX` (`TensorFold`)**:
   - Model MoE architektury `deepseek_v4` (256 routed experts, 6 aktywnych na token, 1 shared expert).
   - Waga modelu w pamięci RAM: wagi MXFP4 zajmujące **155.69 GB** w Unified Memory (zoptymalizowane pod kątem platformy Mac Studio 192 GB).
   - Natywny kontekst: **262 144 tokenów (256k; natywnie 1M, ograniczone ze względu na RAM)** z YaRN RoPE (factor 16, sliding window 128) oraz limitem wyjściowym `max_tokens: 32768`.
   - Akceleracja KV Cache: kompresja **TurboQuant KV 6-bit** (`turboquant_kv_bits: 6.0`), umożliwiająca stabilną obsługę bardzo długich promptów bez przekroczenia limitu RAM.
   - Sprzętowe MTP: Multi-Token Prediction o adaptacyjnej głębokości 3 (`mtp_enabled: true`, `mtp_adaptive_max_depth: 3`).
   - Parsowanie rozumowania: `reasoning_parser: "deepseek_v4"`, odblokowane myślenie (`enable_thinking: true`, `thinking_budget_enabled: false`, budżet bazowy 32k tokenów).
   - Kalibracja samplingu: `temperature: 0.6`, `top_p: 0.95`, `top_k: 40`, `repetition_penalty: 1.00`, `presence_penalty: 0.00`, `min_p: 0.01`.
   - Profile wykonawcze: zdefiniowano profil `work` z pełnym oknem 1M w `model_profiles.json`.
   - Weryfikacja: pomyślnie przetestowano bezpośrednie wywołanie agenta z linii poleceń (`hermes -m DeepSeek-V4-Flash-0731-MXFP4-MLX -z "..."`), uzyskując poprawną odpowiedź w języku polskim z natywnym blokiem `reasoning_content`.



---

## 🚀 6. Aktualizacja: Włączenie MiniMax-M3-ConfigI-MLX (Październik 2026)

Do rejestru oMLX i konfiguracji Hermes Agenta dołączono multimodalny model MoE, rozszerzając bazę z 21 do **22 modeli**:

1. **`MiniMax-M3-ConfigI-MLX` (`thetom-ai`)**:
   - Model MoE architektury `minimax_m3_vl` (60 warstw, 128 lokalnych ekspertów, top-4 routed experts, 1 shared expert, multimodalny projektor VLM).
   - Waga modelu w pamięci RAM: wagi ConfigI zajmujące **~156 GB** w Unified Memory (atencja 4/8-bit, eksperty 2–3-bit).
   - Okno kontekstu: **131 072 tokenów (128k; natywnie 1M, zredukowane ze względu na 192 GB RAM)** z limitem wyjściowym `max_tokens: 32768`.
   - Parsowanie rozumowania: `reasoning_parser: "minimax_m3"`, natywne tagi `<mm:think>` i `</mm:think>`, odblokowane myślenie (`enable_thinking: true`).
   - Kalibracja samplingu: `temperature: 1.0`, `top_p: 0.95`, `top_k: 40`, `repetition_penalty: 1.00`, `presence_penalty: 0.00`, `min_p: 0.01`.
   - Flaga wizji: `supports_vision: true` w konfiguracji Hermesa (`config.yaml`).
   - Synchronizacja: wdrożono przez `./switch-variant.sh 1` do `~/.hermes/config.yaml` oraz `~/.omlx/model_settings.json`.

---

## 🚀 7. Aktualizacja: Usunięcie modelu testowego Bielik-11B-v3.0-Huzar-MLX-8bit-v1 (Październik 2026)

Usunięto model testowy `Bielik-11B-v3.0-Huzar-MLX-8bit-v1` ze wszystkich konfiguracji oMLX i Hermes Agenta (`config.*.yaml`, `model_settings.*.json`, `~/.hermes/config.yaml`, `~/.omlx/model_settings.json`). 
- Model ten służył wyłącznie do celów badawczo-testowych i nie jest przeznaczony do developmentu agentowego w Hermesie.
- Jako oficjalny polski model językowy w środowisku pozostaje `Bielik-11B-v3.0-Instruct-MLX-8bit`.
- Aktualna liczba aktywnych modeli w rejestrze wynosi **21 modeli produkcyjnych**.

---

## 🚀 8. Aktualizacja: Usunięcie lokalnego fine-tune Qwen3.8-27B-FP16_huzar_v1 (Październik 2026)

Usunięto lokalny model fine-tune `Qwen3.8-27B-FP16_huzar_v1` ze wszystkich konfiguracji oMLX i Hermesa (`config.*.yaml`, `model_settings.*.json`, `~/.hermes/config.yaml`, `~/.omlx/model_settings.json`).
- W rejestrze modeli 27B/Flash pozostają oficjalne, zoptymalizowane wersje produkcyjne: `Qwen3.8-27B-Uncensored-MLX`, `Qwen3.8-27B-MTPLX-Optimized-Quality-FP16`, `Qwen3.8-Flash-Next-oQ5e-mtp` oraz `Qwen3.8-Flash-Next-MLX-6bit`.
- Aktualna liczba aktywnych modeli produkcyjnych wynosi **20 modeli**.

---

## 🚀 9. Naprawa: ładowanie MiniMax-M3-ConfigI-MLX w oMLX (Październik 2026)

Model nie ładował się w oMLX (`Received 1378 parameters not in model`, następnie `Expected shape (129, 6144, 768) but received (129, 6144, 384)`). Przyczyny leżały w `config.json` kwantyzacji `thetom-ai/MiniMax-M3-ConfigI-MLX`:
1. **Brak `vision_config`** – oMLX klasyfikował model jako text-only (`type: llm`) i budował go bez wieży wizyjnej, mimo że wagi zawierają `vision_tower` (515 tensorów). Dodano `vision_config` z oryginalnego `MiniMaxAI/MiniMax-M3` (hidden 1280, 32 warstwy, FFN 5120 – zgodne z wagami).
2. **Brak wpisów kwantyzacji `switch_mlp.gate_up_proj`** – loader łączy `gate_proj` i `up_proj` w `gate_up_proj`, a per-warstwowa kwantyzacja ConfigI (eksperty 2-bit) nie zawierała takiego klucza, więc przyjmowano domyślne 4 bity. Dodano 114 wpisów (w `quantization` i `quantization_config`) z bitami `gate_proj`.

Zmiany są w pliku poza repozytorium (`~/.lmstudio/models/thetom-ai/MiniMax-M3-ConfigI-MLX/config.json`, kopia oryginału: `config.json.bak-no-vision_config`) i trzeba je powtórzyć po ponownym pobraniu modelu. Po `POST /admin/api/reload` model jest wykrywany jako `vlm` i ładuje się poprawnie; test: odpowiedź po polsku z blokiem rozumowania, ~23.6 tok/s.

---

## 🚀 10. Konsolidacja i eliminacja duplikatów modeli (Październik 2026)

Przeprowadzono gruntowną optymalizację rejestru modeli, redukując liczbę pozycji z 20 do **15 kluczowych, wyspecjalizowanych modeli produkcyjnych**. Wyeliminowano zbędne warianty kwantyzacji dublujące te same modele bazowe:

1. **DeepSeek-V4-Flash**:
   - Pozostawiono: flagowy `DeepSeek-V4-Flash-0731-MXFP4-MLX` (~155 GB, najwyższa jakość, MTP depth 3) oraz lżejszy `DeepSeek-V4-Flash-0731-AWQ` (~100 GB z MTP).
   - Usunięto z konfiguracji: `DeepSeek-V4-Flash-MLX-mixed-4_8bit` oraz `DeepSeek-V4-Flash-ConfigI-MLX`.
2. **Qwen3-Coder-Next**:
   - Pozostawiono: `Qwen3-Coder-Next-MLX-9bit` (wyższa precyzja wag kodera dla 192 GB RAM).
   - Usunięto z konfiguracji: `Qwen3-Coder-Next-MLX-8bit`.
3. **Qwen3.8-Flash-Next**:
   - Pozostawiono: `Qwen3.8-Flash-Next-oQ5e-mtp` (lżejszy, iMatrix oraz sprzętowa akceleracja MTP).
   - Usunięto z konfiguracji: `Qwen3.8-Flash-Next-MLX-6bit`.
4. **Klasa 27B**:
   - Pozostawiono: `Qwen3.8-27B-Uncensored-MLX` jako dedykowany i stały kompresor wariantu 2.
   - Usunięto z konfiguracji: `Qwen3.8-27B-MTPLX-Optimized-Quality-FP16`.

Zsynchronizowano konfiguracje oMLX i Hermesa za pomocą `./switch-variant.sh 1`.

---

## 🚀 11. Rozszerzenie bazy do 17 modeli: Cyber-Tiel-Coder-35B oraz Qwen3.8-Flash-Next-MTPLX-Speed (Październik 2026)

Włączono do konfiguracji Hermesa i serwera oMLX dwa nowe, wyspecjalizowane modele pobrane do `~/.lmstudio/models`:

1. **`Cyber-Tiel-Coder-35B-A3B-MLX-oQ6e-MTP`** (`peculiar-ragdoll`):
   - Architektura: `qwen3_5_moe` (`Qwen3_5MoeForConditionalGeneration`), 40 warstw, 256 ekspertów (top-8 routed, zaledwie ~3B aktywnych parametrów na token).
   - Kwantyzacja: `oQ6e` (OpenQuant 6-bit) kalibrowana na zbiorze `oqe_code_multilingual` (iMatrix).
   - Rozmiar: ~31.7 GB w RAM (tekst: ~30.8 GB, wizja: ~0.9 GB).
   - Okno kontekstu: 262 144 (256k), wyjście 32 768 tokenów.
   - Multimodalność i reasoning: VLM (`supports_vision: true`), standardowy parser rozumowania `qwen_3_5` (`<think>` / `</think>`).
   - Rola: lekki, błyskawiczny Coder w pętlach agentowych (`run_command`, edycja plików), stanowiący lżejszą i szybszą alternatywę dla gęstego modelu `Qwen3-Coder-Next-MLX-9bit`.

2. **`Qwen3.8-Flash-Next-MTPLX-Optimized-Speed`** (`Youssofal`):
   - Architektura: `qwen4_exp` (`Qwen4ExpForConditionalGeneration`), 48 warstw, 512 ekspertów (top-10 routed).
   - Kwantyzacja & Akceleracja: zintegrowany `mtplx_runtime.json` (v2.9.3) z wielopoziomowym schematem (4-bit rdzeń, 8-bit krytyczne warstwy, zachowane BF16), MTP depth 3 oraz dedykowana tablica ngramów (`ngram-table.safetensors`, 32 GB).
   - Rozmiar: ~120.8 GB w RAM.
   - Prędkość: pomiary wykazują aż **~73.5 tok/s** (1.68x przyspieszenie względem autoregresji 43.8 tok/s).
   - Okno kontekstu: 262 144 (256k), wyjście 32 768 tokenów, VLM (`supports_vision: true`), parser `qwen_3_5`.
   - Rola: profil maksymalnego throughputu generowania do długich, interaktywnych sesji z agentem. Współistnieje obok dokładniejszego modelu `Qwen3.8-Flash-Next-oQ5e-mtp` (GBP-DE).

Zaktualizowano pliki `config.*.yaml`, `model_settings.*.json`, `konfiguracja-modeli.md`, `README.md` oraz `GEMINI.md`.

---

## 🚀 14. Naprawa: ładowanie Qwen3.8-Flash-Next-MTPLX-Optimized-Speed w oMLX (Październik 2026)

Model `Youssofal/Qwen3.8-Flash-Next-MTPLX-Optimized-Speed` zgłaszał błąd ładowania `HTTP 409: Model failed to load: VLM load failed: Received 1 parameters not in model: language_model.model.layers.1.ple.conv_weight.; LLM fallback also failed: Model type qwen4_exp not supported.`

### Zdiagnozowane przyczyny i wdrożone rozwiązania:
1. **Niezgodność nazwy wagi splotu 1D w warstwie PLE (`conv_weight` vs `conv1d.weight`):**
   - W pliku `model-00018-of-00019.safetensors` oraz `model.safetensors.index.json` klucz tensora splotu warstwy 1 PLE został wyeksportowany pod nazwą `language_model.model.layers.1.ple.conv_weight`.
   - Moduł architektury MLX (`Qwen4ExpPLELayer` w `language.py`) definiuje moduł splotu jako `self.conv1d = nn.Conv1d(...)`, ściśle oczekując klucza `language_model.model.layers.1.ple.conv1d.weight`.
   - Utworzono kopię zapasową shardu 18 (`.bak`) oraz indeksu, i zaktualizowano klucz tensora na `conv1d.weight`.

2. **N-gram Embedding: Format monolityczny MTPLX vs shardy oMLX (`Missing 128 parameters`):**
   - Po rozwiązaniu problemu splotu, oMLX zgłosił brak 128 parametrów: `language_model.model.layers.1.ple.ple_embedding.ngram_embedding.shards.0.weight` .. `shards.127.weight`.
   - Repozytorium upstreamowe `Youssofal` zostało przygotowane pod autorski silnik MTPLX i scaliło 128 shardów N-gram do pojedynczego pliku monolitycznego `ngram-table.safetensors` (zawierającego `ngram.weight`, `ngram.scales`, `ngram.biases` o 320 001 536 wierszach), usuwając podział na shardy z indeksu i pliku konfiguracyjnego.
   - oMLX (poprzez moduł zgodności `mlx_vlm_qwen4_exp_compat`) w trybach `resident` i `mmap` wymaga standardowego podziału tabeli N-gram na 128 shardów (po 2 500 012 wierszy na shard), obecności konfiguracji kwantyzacji (`bits: 4, group_size: 32, mode: affine`) w `config.json` oraz mapowania w `model.safetensors.index.json`.
   - Wygenerowano natywnie w MLX 8 zbalansowanych plików safetensors (`model-ngram-00001-of-00008.safetensors` do `00008`, po 16 shardów / ~3.73 GB każdy) zawierających precyzyjne wycinki tabeli (`weight`, `scales`, `biases`).
   - Zaktualizowano `config.json` o 128 wpisów `shards.{i}` w sekcji `quantization` (kopia oryginału w `config.json.bak`).
   - Do `model.safetensors.index.json` dodano 384 nowe klucze mapujące tenzory N-gram do nowych plików shardów.

### Wyniki weryfikacji:
- Endpoint oMLX `POST /admin/api/reload` pomyślnie zaindeksował model.
- Test inferencji `/v1/chat/completions`: model załadował się do Unified Memory w 36s, osiągając generowanie **41.1 tok/s** z czasem do pierwszego tokenu (TTFT) zaledwie **0.16s**.
- Test Hermes CLI: `hermes -z "Napisz jedno słowo: SUKCES" -m "Qwen3.8-Flash-Next-MTPLX-Optimized-Speed"` zwrócił poprawnie `SUKCES`.

---

## 🚀 15. Aktualizacja do oMLX 0.7.2 oraz Splash M1 1.3.2-m1.2 i pełny audyt 19 modeli (Październik 2026)

### 1. Aktualizacja silnika Splash do wersji `1.3.2-m1.2` (`paperniuk/splash`):
- Zaktualizowano binarkę `/opt/homebrew/bin/splash-m1` z `1.3.2-m1.1` do **`1.3.2-m1.2`** (wsparcie dla Apple GPU family 8 – M2 Ultra).
- Nowy algorytm kalibracji Neural Engine FFN split zwiększył udział ANE z `0.24` do **`0.26`** dla bloków $\ge 533$ wierszy, skracając czas warstwy FFN z `70.5 ms` (sam GPU) do **`53.1 ms`** (GPU + ANE).
- Zweryfikowano działanie `Qwen3.8-27B-Uncensored-MLX-SPLASH` z cache KV na SSD i w Hermes CLI (~42.7 tok/s).

### 2. Diagnostyka i naprawa `Qwen3.8-Flash-Next-oQ5e-mtp` (Affine `hc_fused` + Lightning MTP):
- Naprawiono ładowanie modelu poprzez zmianę `model_type_override` z `"llm"` na `"vlm"` (architektura `qwen4_exp` wymaga silnika `mlx_vlm`), dodano `reasoning_parser: "qwen_3_5"`, `thinking_budget_tokens: 32768`, `presence_penalty: 0.0` oraz `turboquant_skip_last: true`.
- Potwierdzono, że w przeciwieństwie do wersji `Speed` (gdzie wagi miksera HC są w nieskwantyzowanym BF16), wariant `oQ5e` posiada wszystkie 296 tensorów Hyper-Connection w formacie **Affine 6-bit / group 64**, dzięki czemu oMLX 0.7.2 kompiluje dla niego **100 dedykowanych ścieżek `hc_fused`** na GPU.
- Wbudowane tensory `mtp.` uruchamiają natywne **Lightning MTP**, osiągając **72.5% akceptacji draftów** (2.50 tok/cykl).

### 3. Kompleksowy audyt i optymalizacja wszystkich 19 modeli pod oMLX 0.7.2:
- **`Qwen3.8-27B-Coder390-...-MTP-DFlash2`:** Usunięto konflikt jednoczesnego włączenia `mtp_enabled: true`, `dflash_enabled: true` i `vlm_mtp_enabled: true` (powodował odrzucenie całego wpisu przez walidator `ModelSettings.from_dict()` w oMLX 0.7.2). Pozostawiono natywną głowicę **`mtp_enabled: true`** (`mtp-bf16.safetensors` dopasowane do destylacji Coder390) oraz `turboquant_kv_enabled: true` (8-bit, `skip_last: true`).
- **`Qwen3.8-Flash-Next-MTPLX-Optimized-Speed`:** Wyłączono `mtp_enabled: false` (plik sidecar `mtp.safetensors` ma kontrakt `qwen4-next`, co powodowało błąd `HTTP 400` przy zapisie ustawień w oMLX 0.7.2; model korzysta z 128 shardów N-gram) oraz włączono nową flagę **`qwen4_gdn_decode_wide_proj: true`** (scalony kernel dekodowania GDN dla projekcji 4-bit/gs32).
- **`Qwen3.8-27B-Uncensored-MLX` i `Qwen3.8-27B-FP16_huzar_v1`:** Podpięto lokalny model pomocniczy **`dflash_draft_model: "Qwen3.8-27B-DFlash2"`** przy `dflash_enabled: true` oraz ujednolicono `turboquant_skip_last: true`.
- **`Qwen3-235B-A22B-MLX-4bit` i `Laguna-S-2.1-MLX-8bit`:** Włączono kompresję `turboquant_kv_enabled: true` (8-bit, `skip_last: true`) dla `Qwen3-235B` oraz usunięto nieobsługiwany w xgrammar `reasoning_parser: "poolside_v1"` z `Laguna-S-2.1` (oMLX 0.7.2 automatycznie używa natywnego parsera `laguna`).
- **Walidacja API:** Wszystkie 19 modeli zarejestrowanych w oMLX pomyślnie przechodzi walidację `PUT /admin/api/models/{id}/settings` ze statusem `200 OK`.

---

## 🚀 16. Aktualizacja do oMLX 0.7.3.dev2 oraz analiza skalowania prędkości `DeepSeek-V4-Flash-0731-MXFP4-MLX` w funkcji kontekstu (Październik 2026)

### 1. Walidacja i nowości w `oMLX 0.7.3.dev2` (`mlx-vlm 0.7.10`):
- Zweryfikowano wszystkie 19 modeli w `model_settings.json` za pomocą `omlx.model_settings.ModelSettings.from_dict()` z wbudowanego środowiska Python w `/Applications/oMLX.app` (`0` błędów, `0` nieznanych kluczy).
- Potwierdzono automatyczne korzyści z nowej wersji: szybszy DFlash2 (`+16%` do `+33%` tok/s) dzięki uruchomieniu draftera `bf16` w `fp16` z akumulacją rezydualną `fp32` dla modeli 27B (`Qwen3.8-27B-Uncensored-MLX`, `Qwen3.8-27B-FP16_huzar_v1`), zespolone kernele dekodowania dla `MiniMax-M3-ConfigI-MLX` (`+14%` do `+23%` decode), udoskonalony *batch park backoff* w Lightning MTP oraz poprawki separacji `<think>`, obsługi `tool_choice: none` i miniatur obrazów z narzędzi MCP.

### 2. Analiza telemetrii `server.log`: dlaczego `DeepSeek-V4-Flash-0731-MXFP4-MLX` zwalnia z ~32–34 TG do ~21–24 TG przy >210k kontekstu?
Na podstawie 126 wpisów `Chat completion` oraz statystyk `MTP[...]` w `~/.omlx/logs/server.log` zestawiono wyniki przed aktualizacją (`oMLX 0.7.2`) i po aktualizacji (`oMLX 0.7.3.dev2` o godz. 13:01):

| Godzina | Wersja oMLX | Kontekst (`prompt`) | Krok `backbone / cykl` | Akceptacja DSpark MTP (`tok/cykl`) | Prędkość (`TG tok/s`) |
| :--- | :--- | ---: | ---: | ---: | ---: |
| `03:02 – 03:06` | `0.7.2` | **9 623 – 41 708** | `92.1 – 102.3 ms` | `3.30 – 3.65` (89–96%) | **31.0 – 34.6 tok/s** |
| `03:23:13` | `0.7.2` | **63 578** | `101.2 ms` | `3.03` (85.2%) | **28.3 tok/s** |
| `07:39 – 07:48` | `0.7.2` | **213 534 – 225 841** | `121.8 – 132.1 ms` | `2.58 – 2.76` (80–83%) | **20.9 – 21.7 tok/s** |
| `14:31:28` | `0.7.3.dev2` | **226 775** | `127.6 ms` | `2.88` (81.3%) | **21.5 tok/s** |
| `14:35:06` | `0.7.3.dev2` | **232 273** | `125.2 ms` | `3.10` (88.1%) | **23.7 tok/s** |
| `14:36:24` | `0.7.3.dev2` | **161 154** | `115.0 ms` | `2.98` (84.3%) | **24.7 tok/s** |
| `14:39:58` | `0.7.3.dev2` | **66 709** | **`95.0 ms`** | **`3.01` (92.5%)** | **30.0 tok/s** |

- **Wniosek 1 (brak regresji):** Przy identycznym rozmiarze kontekstu (`~65k` oraz `~226k` tokenów) `oMLX 0.7.3.dev2` jest o `~1–1.5 tok/s` szybszy od `0.7.2`. Gdy sesja została skompresowana z `232 273` do `66 709` tokenów, prędkość natychmiast wróciła do **`30.0 tok/s`**.
- **Wniosek 2 (wyłączenie TurboQuant KV przez *attention sinks* i koszt pamięci):** Przy starcie modelu oMLX loguje `TurboQuant disabled: model uses attention sinks, which are not supported by TurboQuant's quantized attention kernels; keeping fp16 KV cache`. Sam model zajmuje `158.84 GB` RAM, więc powyżej `225k` tokenów osiągany jest próg *Soft memory pressure* (`current=164.3GB, soft=164.1GB`), a koszt przeszukiwania kontekstu przez kernel `DSV4F/M2 v25 MMA indexer score` wydłuża pojedynczy cykl `backbone` z `~95 ms` do `~128 ms` (+35%).
- **Wniosek 3 (współczynnik akceptacji `embedded DSpark` MTP przy `tool_calls`):** Na krótkim kontekście 3-etapowy drafter DSpark trafia `91–96%` tokenów (`~3.5 tok/cykl`), natomiast przy `>210k` tokenów i generowaniu rozbudowanych wywołań narzędzi (`finish_reason=tool_calls`) akceptacja spada do `80–84%` (`2.6–2.9 tok/cykl`), co razem z dłuższym krokiem `backbone` daje `~21–24 tok/s`.

---

## 🚀 17. Wdrożenie oMLX 0.7.3rc1, Apple MLX 0.32.4 oraz Splash M1 1.4.0-m1 – Profilowanie Kompresora Wariantu 2 i Architektury Flash-Next (27 Października 2026)

### 1. Zidentyfikowane i wdrożone aktualizacje środowiska:
- **oMLX 0.7.3rc1** (build `261027180332`):
  * Bazowy silnik: **Apple MLX `0.32.4`**, `mlx_metal 0.32.4`, `mlx-lm 0.32.3.dev8` (`0d4d3d04`), `mlx-vlm 0.7.10`.
  * Nowy schemat `ModelSettings`: dodano opcjonalne pola `activation_fp16_enabled: bool = False` (recasting liści BF16 do natywnego FP16 na M1/M2) oraz `gpu_power_limit_w: int | None = None`. Wszystkie 19 modeli przechodzi walidację w 100% z 0 błędami.
- **Splash M1 1.4.0-m1 (`paperniuk/splash`):**
  * Zaktualizowano launcher `/opt/homebrew/bin/splash-m1` z `1.3.2-m1.2` do **`1.4.0-m1`** (instalacja pod `~/Library/Application Support/Splash-M1/1.4.0-m1`).
  * Potwierdzono pomyślną kalibrację Neural Engine FFN split (share `0.26`, czas warstwy FFN: 52.1 ms na GPU+ANE vs 70.5 ms na samym GPU) oraz poprawność detekcji przez `omlx.engine.splash.find_splash_binary()`.

### 2. Analiza kluczowych zmian w changelogu pod kątem Hermesa i oMLX:
- **Natywna obsługa Attention Sinks w TurboQuant KV (PR #4856):** Zespolone kernele `compressed_sparse_attention` i `packed_sparse_attention` przyjmują bufor `sinks: mx.array`. Rozwiązuje to problem wyłączania TurboQuant na głębokim oknie w `DeepSeek-V4-Flash-0731-MXFP4-MLX`.
- **Akceleracja pętli dekodowania Qwen3.8-Flash-Next (PR #4880):** Przyspieszenie dekodowania w architekturze Qwen4/Flash-Next (+24% na M3 Ultra, pełna rezydentność w 192 GB RAM w oMLX z prędkością **73.5 tok/s**).
- **Zabezpieczenie pętli agenta Hermes (`incomplete_tool_call`, PR #4869):** Przy urwanym generowaniu bloku narzędzia oMLX zwraca precyzyjny kod błędu HTTP `incomplete_tool_call` zamiast tekstu z fałszywym `finish_reason: stop`.
- **Relaksacja limitu czasu kontekstu Metal (PR #4872):** Zwiększony timeout compute context na procesorach M1/M2 Ultra całkowicie zapobiega błędom `Metal 0000000e` przy długich prefillach (256k) i VLM.
- **Naprawa podwójnego `<image>` w Unlimited-OCR (PR #4822):** Wyeliminowano powielanie tagu `<image>`, co przywraca stabilny OCR dla `Unlimited-OCR-8bit`.
- **Weryfikacja draftów Lightning MTP (PR #4813, #4612):** Weryfikacja w 100% zgodna z arytmetyką dekodowania (*decode-exact*).

### 3. Analiza architektoniczna: Qwen3.8-Flash-Next w oMLX vs Splash:
- **Stan na dysku:** Posiadamy modele w natywnym formacie MLX safetensors (`Qwen3.8-Flash-Next-oQ5e-mtp` ~125 GB oraz `Qwen3.8-Flash-Next-MTPLX-Optimized-Speed` ~145 GB).
- **Format w Splash:** Splash obsługuje `Flash-Next` **wyłącznie z formatu GGUF** (`_GGUF_ONLY_FAMILIES = frozenset({'Qwen3.8-Flash-Next', 'Flint'})`). Modele MLX safetensors są odrzucane (`error: Qwen3.8-Flash-Next loads from a GGUF only`).
- **Werdykt dla Mac Studio 192 GB RAM:** Splash został zoptymalizowany pod maszyny z $\le$64 GB RAM, strumieniując 30-gigabajtową tablicę n-gramów PLE z dysku SSD (`--ple-memory 2G`) i uzyskując na M1 Max ~47 tok/s. Na naszym Mac Studio z potężną pamięcią **192 GB Unified Memory** model mieści się w 100% w RAM bez wąskich gardeł SSD, osiągając w oMLX z Lightning MTP aż **73.5 – 75+ tok/s**. Rekomendowane jest pozostanie przy silniku oMLX dla tego modelu.

### 4. Benchmark i weryfikacja Wariantu 2 (Dedykowany Kompresor Splash 1.4.0-m1):
Przełączono system skryptem `./switch-variant.sh 2 --local` i zmierzono parametry kompresji rzeczywistego kontekstu (2 168 tokenów):
- **Prędkość generowania (Decode):** **`63.99 tok/s`** (skok z 42.7 tok/s w Splash 1.3.2-m1.2, **+49.8%**).
- **Akceptacja spekulatywna DFlash2:** **`3.92 tok/cykl`** (blisko 4 tokeny na cykl zegara Metal).
- **TTFT:** **`0.31 s`** (krótki prompt) do **`6.53 s`** (pełny prefill 2.2k tokenów ze średnią prędkością prefillu ~332 tok/s).
- **Czas pełnej kompresji kontekstu (250 tokenów podsumowania):** **`10.50 s`**.
- **Współistnienie w 192 GB RAM:** Model główny `Qwen3.5-122B` (~92 GB) + kompresor `Qwen 27B Splash` (~15.2 GB, `is_pinned: true`) = **~107 GB**, pozostawiając ~85 GB wolnego RAM-u na dynamiczne bufory. Watchdog `omlx-single-model-guard` zachowuje oba modele.
- **Rekomendacja dla modeli >150 GB:** Podczas sesji z `DeepSeek-V4-Flash MXFP4` (158.8 GB) lub `MiniMax-M3` (156 GB) należy bezwzględnie używać **Wariantu 1** (`./switch-variant.sh 1`), aby uniknąć przekroczenia dynamicznego limitu pamięci oMLX (178.5 GB).

---

## 🚀 18. Wdrożenie i pełna integracja nowego modelu `flint-oQ8e` (28 Października 2026)

### 1. Geneza modelu i architektura Recursive Flint:
- **Twórcy:** Recursive Superintelligence (zespół Richarda Sochera), model zbudowany przy użyciu systemu zautomatyzowanego badania AI *Eureka Machine*.
- **Architektura (`FlintForCausalLM`):**
  * Łączna liczba parametrów: **39.8 miliarda** (MoE).
  * Aktywne parametry: **2.5 miliarda parametrów na token** (256 ekspertów, top-k 6 aktywnych ekspertów + shared expert).
  * Warstwy: 49 warstw hybrydowych (sliding-window 513 oraz full attention).
  * Okno kontekstu: **262 144 tokenów (256k)**.
  * Zoptymalizowany pod autonomiczne agentowe kodowanie (SWE-bench Verified / Pro, Terminal-Bench 2.1) oraz wieloetapowe wywołania narzędzi.
- **Wersja wag:** `mlx-community/flint-oQ8e` – kwantyzacja oQ / iMatrix 8-bit affine, zajmująca **39.44 GB** na dysku i w pamięci RAM.

### 2. Integracja z silnikiem oMLX 0.7.3rc1:
- **Klasa silnika:** Model obsługiwany przez `VLMBatchedEngine` (`VLM_NATIVE_TEXT_MODEL_TYPES = {"flint"}`).
- **Zespolone kernele:** oMLX automatycznie aplikuje dedykowany patch dekodowania `apply_flint_decode_patch()` (`omlx_flint_router_topk` + weighted MoE combine) oraz rotacyjny bufor `RotatingKVCache` z blokami wyrównanymi do okna 513 tokenów.
- **Kalibracja ustawień w `model_settings.json`:**
  * `max_context_window`: 262144
  * `max_tokens`: 32768
  * `temperature`: 0.6, `top_p`: 0.95, `top_k`: 20, `repetition_penalty`: 1.05, `min_p`: 0.01, `presence_penalty`: 0.0
  * `enable_thinking`: true (`forced_ct_kwargs`: `["enable_thinking"]`, `chat_template_kwargs`: `{"enable_thinking": true}`)
  * `turboquant_kv_enabled`: true, `turboquant_kv_bits`: 8.0, `turboquant_skip_last`: true
  * `model_type_override`: "vlm"

### 3. Pomiary wydajności i weryfikacja:
- **Szybkość generowania:** **`54.81 – 74.1 tok/s`** przy aktywnym rozumowaniu `<think>` (generowanie 220 tokenów w 15.49 s przy prompt kontekście 13 293 tokenów = 74.1 tok/s).
- **Czas prefillu (TTFT):** **`0.26 s`** przy szybkości ewaluacji promptu na poziomie **`607 tok/s`**.
- **Weryfikacja agentowa Hermes:** Pomyślnie wykonano zapytania z wywołaniami narzędzi (`tool_calls`), pobieraniem danych z terminala CLI (`date`) oraz generowaniem tekstu w języku polskim.

### 4. Aktualizacja katalogu modeli:
- Liczba modeli w konfiguracji Hermesa wzrosła z 17 do **18**.
- Łączna liczba wpisów w `model_settings.json` wynosi **20** (18 modeli Hermesa + 2 lokalne modele Huzar).

---

## 🚀 19. Wdrożenie oMLX 0.7.4.dev1 (build 3628), Splash M1 1.5.0-m1 oraz optymalizacja `activation_fp16_enabled` dla Qwen3.8-Flash-Next (4 Listopada 2026)

### 1. Aktualizacja środowiska wykonawczego:
- **oMLX `0.7.4.dev1` (build `3628`):**
  * Silnik bazowy: **Apple MLX `0.32.4`**, `mlx-lm 0.32.3.dev8+g0d4d3d04f`, **`mlx-vlm 0.7.11`**.
  * Schemat `ModelSettings` rozrósł się do 86 pól (m.in. `a8_prefill_enabled`, `a8_prefill_min_tokens`, `deepseek_v41_ced_prefill_enabled`, `prefill_helper_node_id`, `activation_fp16_enabled`, `dflash_draft_quant_*`). Wszystkie 20 modeli w `model_settings.json` przechodzi walidację z `0` błędami i `0` nieznanymi kluczami.
- **Splash M1 `1.5.0-m1` (`paperniuk/splash`):**
  * Zaktualizowano `/opt/homebrew/bin/splash-m1` z `1.4.0-m1` do **`1.5.0-m1`**.
  * Najważniejsze zmiany dla M2 Ultra (60 rdzeni GPU, 32 rdzenie ANE):
    - *Prefill Tail & ANE (#32):* Ostatni blok prefillu nie jest przycinany poniżej minimum Neural Engine (-30 do -70 ms TTFT).
    - *Long-Context Prefill Attention (#33):* Skalowanie podziału uwagi podczas prefillu z liczbą rdzeni GPU (+3.5% przy 64k, +7.4% przy 128k–256k).
    - *Host Steps (#38) & Column Tile for MoE (#29):* Usunięcie aktywnego wirowania wątków hosta na M1/M2 oraz rejestr GEMV dla małych kafelków MoE.
    - *Quantized MoE Router (#599):* Redukcja odczytów routera MoE z 84 MB do 22 MB/cykl.
  * Ponowna kalibracja Neural Engine FFN split na M2 Ultra ustawiła udział ANE na **`share 0.26`** (dla bloków $\ge 529$ wierszy: **53.1 ms** GPU+ANE vs 70.1 ms sam GPU). W teście `Qwen3.8-27B-Uncensored-MLX-SPLASH` osiągnięto **60.5 tok/s** (`3.5 tok/cykl`) z aktywną deduplikacją bloków KV.

### 2. Diagnoza i naprawa nowego kernela `attn_fused` (PR #4901) w `Qwen3.8-Flash-Next` na M2 Ultra:
- W `oMLX 0.7.4.dev1` wprowadzono zespolone kernele uwagi `attn_fused.py` (PR #4901: `omlx_qwen4_attn_prep_qk`, `omlx_qwen4_attn_sdpa1_gate`, `omlx_qwen4_attn_sdpa2_gate`) oraz wsparcie FP16 w `hc_fused` i `gdn_prework` (PR #5028) i 8-bit `out_proj` w GDN (PR #4988).
- **Wykryty problem na M2 Ultra w `bfloat16`:** Ponieważ M2 Ultra emuluje `bfloat16` programowo, kernel `omlx_qwen4_attn_sdpa2_gate` (`plan=2`, `threadgroup=(1024, 1, 1)`) przekraczał limit rejestrów na wątek i rzucał wyjątek `ValueError: Thread group size (1024) is greater than the maximum allowed threads per threadgroup (896)`, co ustawiało `_DISABLED = True` i wyłączało cały moduł `attn_fused` (w tym `prep_qk` i `plan=1`).
- **Rozwiązanie (`"activation_fp16_enabled": true`):**
  * Włączenie `"activation_fp16_enabled": true` dla `Qwen3.8-Flash-Next-oQ5e-mtp` oraz `Qwen3.8-Flash-Next-MTPLX-Optimized-Speed` konwertuje po załadowaniu 2 471 liści `bfloat16 -> float16` (`activation dtype: bfloat16 -> float16 (2471 tensors)`).
  * W natywnym `float16` na M2 Ultra zużycie rejestrów shadera spada i **oba plany `attn_fused` (`plan=1` oraz `plan=2`) kompilują się i wykonują bezbłędnie (`SUCCESS!`)**.
  * Prędkość generowania `Qwen3.8-Flash-Next-oQ5e-mtp` na czystym przebiegu rozumowania (1024 tokeny) wzrosła z **`39.62 tok/s`** (`bfloat16`) do **`62.56 tok/s`** (`float16`, **+58%**, TTFT `0.48s`), a na generowaniu kodu osiąga do **`~97 tok/s`** (`6.00 tok/cykl`, `backbone=61.5ms`).
  * Dla modeli `DeepSeek-V4-Flash` oraz gęstych `Qwen3.8-27B` pozostawiono `activation_fp16_enabled: false`, gdyż ich dedykowane kernele (`wsdpa_attention.py`, `qwen35_packed_linear.py`) wymagają `bfloat16`.

---

## 🚀 20. Wdrożenie 7 Nowych Modeli MLX/MTP (Gemma 4, GLM 5.3 Flash 320B, Qwen 3.8 oQ6e, Bonsai-2, Nanbeige 4.3), Sufit Pamięci 186 GB i Archiwizacja `[HDD]` (12 Listopada 2026)

### 1. Audyt środowiska i sufitu pamięci Metal GPU (186 GB):
- Zweryfikowano wersje: `oMLX 0.7.4.dev1`, `MLX 0.32.4`, `mlx-lm 0.32.3.dev8`, `mlx-vlm 0.7.11` oraz `Splash M1 1.6.0-m1` (`/opt/homebrew/bin/splash-m1`, automatycznie wybierany przez oMLX na M2 Ultra zamiast `splash 1.6.1` przeznaczonego dla M3/M4 GPU family 9).
- Po podniesieniu przez użytkownika limitu pamięci drutowanej GPU w macOS (`sysctl iogpu.wired_limit_mb=186777`), w `settings.json` skonfigurowano:
  * `"prefill_memory_guard": false`
  * `"memory_guard_tier": "custom"`
  * `"memory_guard_custom_ceiling_gb": 186.0`
- Pozwoliło to załadować w 100% do pamięci RAM (bez SSD expert offloadu) gigantyczny model **`GLM-5.3-Flash-oQ4e-mtp`** (**173.86 GB** w RAM).

### 2. Archiwizacja 3 starszych modeli Qwen na dysk USB-C (`[HDD]`) i odzyskanie ~500 GiB na SSD:
- Oczyszczono osierocony cache `/Users/wojcio/.cache/huggingface/hub/models--*` (**+169 GiB**).
- Zastąpiono katalogi 3 starszych modeli na wewnętrznym SSD dowiązaniami symbolicznymi (`symlink`) do identycznych kopii na zewnętrznym dysku `/Volumes/Seagate_Expansion_Drive/LLM` (**+328 GiB** na SSD):
  1. `Qwen/Qwen3-235B-A22B-MLX-4bit` (`[HDD] Qwen3-235B-A22B-MLX-4bit`, 116 GiB)
  2. `inferencerlabs/Qwen3-Coder-Next-MLX-9bit` (`[HDD] Qwen3-Coder-Next-MLX-9bit`, 83 GiB)
  3. `inferencerlabs/Qwen3.5-122B-A10B-MLX-9bit` (`[HDD] Qwen3.5-122B-A10B-MLX-9bit`, 128 GiB)
- Przestawiono domyślny model w Hermesie (`config*.yaml`) oraz oMLX (`model_settings*.json`, `settings.json`) na rezydentny na szybkim SSD **`Qwen3.8-Flash-Next-oQ5e-mtp`**.

### 3. Pobieranie z Watchdogiem i Benchmark 7 Nowych Modeli:
- Zbudowano skrypt pobierający z watchdogiem aktywności (`INACTIVITY_TIMEOUT_SEC = 180`, automatyczne przełączanie `HF_XET_HIGH_PERFORMANCE=0` -> `HF_HUB_DISABLE_XET=1` w razie zawieszenia gniazda XET).
- Przetestowano 8 pobranych modeli, odrzucając i usuwając z dysku wolniejszy duplikat `GBP-DE/Qwen3.8-Flash-Next-oQ5e-WLSRefit-MTP` (62.1 tok/s vs 67.5–73.0 tok/s w `oQ5e-mtp`) i pozostawiając **7 nowych modeli**:
  1. **`Jundot/Qwen3.8-Flash-Next-oQ6e-mtp` (`141.08 GB RAM`):** 6-bit iMatrix (oMLX 0.7.3), VLM, `activation_fp16_enabled: true`, Lightning MTP (60.9–69.7%, `2.59 tok/cykl`), **60.62 – 63.92 tok/s**, TTFT **0.58s**.
  2. **`Jundot/GLM-5.3-Flash-oQ4e-mtp` (`173.86 GB RAM`):** 320B MoE (18B akt./tok, `glm5_next`, okno natywne 1M / skonfigurowane 256k), VLM, Fused KDA prework, Lightning MTP (82.5%, `3.00 tok/cykl`), **TTFT 0.17s** (w `bf16`), **25.85 – 29.89 tok/s**.
  3. **`Jundot/GLM-5.3-Flash-oQ2e-mtp` (`102.87 GB RAM`):** 320B MoE w hybrydowym 2-bit oQ2e (4-bit router/shared/embeddings/MTP) — zajmuje o **71 GB mniej RAM** niż `oQ4e`, ładuje się w ~16s, osiąga **32.05 – 37.63 tok/s** (o ~24% szybciej niż `oQ4e`) przy zachowaniu bardzo wysokiej jakości kodu i rozumowania.
  4. **`Jundot/gemma-4-12B-it-oQ8e-mtp` (`13.01 GB RAM`):** Any-to-Any (`gemma4_unified`: tekst/obraz/audio, 256k), 8-bit, `activation_fp16_enabled: true`, Lightning MTP (80.3–92.4%, depth do `d8`), **51.38 – 68.38 tok/s**, TTFT **0.60s**.
  5. **`Jundot/gemma-4-31B-it-oQ6e-mtp` (`26.25 GB RAM`):** Dense 31B VLM (`gemma4`, 256k), 6-bit, `activation_fp16_enabled: true` (+42% speedup), `gemma4_verify_kernel`, Lightning MTP (88.4%, `4.38 tok/cykl`), **32.41 – 34.03 tok/s**, TTFT **0.93s**.
  6. **`Youssofal/Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed` (`8.23 GB RAM`):** 2-bit Hadamard 27B VLM (`prism_hadamard_qwen35`, 256k), automatycznie zwalnia 420 MB nieużywanych biasów t5, **31.41 tok/s**, TTFT **0.77s**.
  7. **`PocketAiHub/Nanbeige4.3-33B-MLX-6bit` (`25.23 GB RAM`):** Dense 33B (`llama`) z gigantycznym oknem **524 288 tokenów (512k)**, TurboQuant KV 8-bit (`skip_last`), **19.42 – 19.58 tok/s**, TTFT **0.93s**.

### 4. Synchronizacja ekosystemu (Hermes + oMLX + OpenCode):
- Zaktualizowano wszystkie pliki w repozytorium Hermesa/oMLX (**25 modeli w Hermesie**, **27 modeli w oMLX**) oraz w repozytorium OpenCode (`/Users/wojcio/Desktop/Devel/opencode_omlx` i `~/.config/opencode`, **27 modeli**).

---

## 📦 21. Inteligentne Zarządzanie Przestrzenią SSD/HDD – Skrypt `move_from_SSD_to_HDD.sh` (12 Listopada 2026)

### 1. Geneza i Wymagania:
- Z uwagi na ciągły rozwój biblioteki modeli LLM na Mac Studio (27 modeli, ponad 1.6 TB wag), wewnętrzny dysk SSD (`/Users/wojcio/.lmstudio/models`) wymagał zautomatyzowanego mechanizmu zwalniania miejsca.
- Użytkownik zlecił stworzenie skryptu `move_from_SSD_to_HDD.sh`, który będzie:
  1. Sprawdzał kiedy realnie dany model był ostatnio uruchamiany / używany.
  2. Proponował modele nieużywane od określonego czasu (domyślnie >14 dni) jako kandydatów do przeniesienia na zewnętrzny talerzowy dysk USB-C (`/Volumes/Seagate_Expansion_Drive/LLM`).
  3. Chronił przed przeniesieniem modele kluczowe: model domyślny (`is_default`) oraz przypięty kompresor (`is_pinned`).
  4. Realizował bezpieczną migrację (wykrycie istniejącej kopii na HDD, weryfikację transferu, utworzenie zerokosztowego symlinka na SSD, dodanie znacznika `[HDD]` w konfiguracjach modeli oMLX i OpenCode oraz wywołanie `POST /admin/api/reload`).

### 2. Architektura Agregacji Użycia Modeli (`move_from_SSD_to_HDD.py`):
Skrypt łączy dane z czterech niezależnych źródeł, zapewniając 100% precyzję:
1. **Rotowane logi serwera oMLX (`~/.omlx/logs/server.log*`):** Parsuje zdarzenia `Loading model: <path>`, `Loaded model: <path>` oraz `Chat completion: model='<id>'`. Daje to milisekundową dokładność dla aktywności z ostatnich dni.
2. **Baza danych SQLite Hermes Agenta (`~/.hermes/state.db`):** Odpytuje tabele `sessions` oraz `session_model_usage` o znaczniki czasu `started_at`, `last_activity_at` i `last_seen` powiązane z nazwami modeli.
3. **Pamięć podręczna API oMLX (`GET /admin/api/models`):** Odczytuje pole `last_access` dla modeli obecnie utrzymywanych w pamięci serwera.
4. **Metadane plików dyskowych (Fallback):** W przypadku modeli pobranych przed okresem rotacji logów, skrypt sprawdza `st_mtime` / `st_atime` plików `config.json` oraz wag `.safetensors`.

### 3. Weryfikacja Działania i Wyniki Audytu:
- Narzędzie przetestowano w trybie audytu: `./move_from_SSD_to_HDD.sh --check`.
- **Wykrycie stanu:**
  * Szybki dysk SSD: 649.7 GiB wolnego miejsca.
  * Zewnętrzny HDD: Podłączony (1682.4 GiB wolnego).
  * Zidentyfikowano 24 modele na SSD oraz 5 modeli już zarchiwizowanych jako linki na HDD.
  * Model domyślny `Qwen3.8-Flash-Next-oQ5e-mtp` został poprawnie oznaczony jako chroniony `🔒 Domyślny model (Chroniony)`.
  * Modele aktywne (np. pobrane dziś `GLM-5.3-Flash-oQ4e/oQ2e`, `Qwen 3.8 oQ6e`, `Gemma 4`, `Nanbeige`, `Bonsai`) otrzymały status `🟢 Aktywny (<7d)`.
  * Dla progu 14 dni skrypt wskazał 14 kandydatów o łącznym rozmiarze **840.1 GiB** (m.in. `Step-3.5-Flash-4bit` 103.2 GB, `DeepSeek-V4-Flash-AWQ` 100.8 GB, `MiniMax-M3` 155.6 GB, `Laguna-S-2.1` 116.3 GB, `Ornith-35B` 65.4 GB).
  * Wiele z tych modeli posiada już identyczne kopie na HDD, co pozwala na natychmiastowe utworzenie symlinków bez konieczności ponownego transferu przez USB-C.

---

## 🧪 22. Porównanie A/B `GLM-5.3-Flash-oQ2e-mtp` vs `oQ4e-mtp`, Analiza Pętli w Sesji Hermesa oraz Tuning 512k / `temp 1.0` (13 Listopada 2026)

### 1. Diagnoza sesji Hermesa `20261019_085129_ca310c` (`GLM-5.3-Flash-oQ2e-mtp`):
* Analiza bazy `~/.hermes/state.db`, `agent.log` / `desktop.log` oraz `~/.omlx/logs/server.log` wykazała, że po przełączeniu w locie starej sesji z `2026-10-19` na `GLM-5.3-Flash-oQ2e-mtp` i wysłaniu zapytania bez narzędziowej akcji na starcie (`16 585` tok prefillu), model wygenerował `8 665` tokenów w samym kanale `reasoning` i wpadł w pętlę powtórzeń (`copy=5989/6083 in 869` cykli MTP), co detektor Hermesa (`chat_completion_helpers.py`) uciął komunikatem `runaway repetition loop`.
* Wykryto dodatkowy mechanizm w `chat_template.jinja` GLM-5.3-Flash: szablon rozpoznaje wyłącznie `reasoning_effort` w `['low', 'high']`, a wszystko inne (w tym domyślne w Hermesie `effort: medium`) wpada w `else 'max'` (**`Reasoning Effort: Max`**), gwałtownie wydłużając fazę `<think>`.

### 2. Kontrolowany test A/B `oQ2e-mtp` vs `oQ4e-mtp` na lokalnym oMLX:
* Oba modele przetestowano kolejno (z pełnym `unload` między przebiegami) na 4 identycznych zadaniach (`1_tool_call_repo`, 5-warunkowa zagadka logiczna, bug-hunt `asyncio`, kombinatoryka `114`):
  * **Tool-calling:** oba przeszły czysto w ~5.4–5.6 s (`oQ4e`: 37 tok, `oQ2e`: 67 tok).
  * **Ładowanie i przepustowość:** `oQ2e` (`102.87 GB`, cold-load **18.87 s**, **30.4–35.1 tok/s**) vs `oQ4e` (`173.73 GB`, cold-load **177.07 s**, **25.0–30.0 tok/s**, wyższa głębokość akceptacji MTP `d3=968/1285` vs `414/546`).
  * **Jakość rozumowania w `<think>`:** w zagadce logicznej `oQ4e` znalazł poprawne rozwiązanie i zauważył dwuznaczność sformułowania, a w kombinatoryce zastosował dowód bijekcją cykliczną (`114`), podczas gdy `oQ2e` zgubił warunek w zagadce logicznej (`"no solutions"`) i grzązł w ręcznym wyliczaniu przypadków.

### 3. Dostosowanie konfiguracji (`omlx_hermes_config` + `opencode_omlx`):
* Z uwagi na zapas RAM (`102.9 GB`) oraz lekki hybrydowy KV cache (`34` warstwy linear attention + `11` warstw MLA: ok. `+0.18 GB` dla `16.6k` tokenów), dla **`GLM-5.3-Flash-oQ2e-mtp`**:
  * podniesiono okno kontekstu do **`524 288` (512k)** w `model_settings*.json`, `config*.yaml`, `opencode.json*` i dokumentacji `.md`,
  * zmieniono `temperature` z `0.7` na **`1.0`** (zgodnie z natywnym `generation_config.json`), aby ograniczyć zapętlanie przy 2-bitowym `<think>`.
* **`GLM-5.3-Flash-oQ4e-mtp`** pozostawiono przy **`262 144` (256k)** i **`temperature: 0.7`** (estymacja `182.28 GB` blisko sufitu `186 GB`).
* Zsynchronizowano konfigurację przez `./switch-variant.sh 1 --local`, przeładowano serwer (`POST /admin/api/reload` $\rightarrow$ `200 OK`) i wypchnięto zmiany do obu repozytoriów (`omlx_hermes_setup` oraz `open_code_config`).

---

## 🧪 23. Benchmark `omlx_bench.sh`, Splash `1.6.1-m1`, Zgłoszenie `MiniMax-M3` (`#5233`) i Usunięcie `GLM-5.3-Flash-oQ2e-mtp` (13 Listopada 2026)

### 1. Nocny pojedynek `GLM-5.3-Flash-oQ2e-mtp` vs `oQ4e-mtp` w OpenCode i powstanie `omlx_bench.sh`:
* Na tym samym zadaniu OpenCode (`describe the repo in this directory `):
  * **`GLM-5.3-Flash-oQ2e-mtp`** (`variant: medium` $\rightarrow$ `Max`) zapętlił się na **69+ turach** (`186 405` tokenów kontekstu, wielokrotne czytanie tych samych plików) i został przerwany po ~25 minutach ([`/Users/wojcio/Desktop/zagladamy_do_muzgu_GLM-5.3-Flash-oQ2e-mtp.md`](file:///Users/wojcio/Desktop/zagladamy_do_muzgu_GLM-5.3-Flash-oQ2e-mtp.md)).
  * **`GLM-5.3-Flash-oQ4e-mtp`** (`variant: high`) ukończył zadanie czysto w **3 tury** (~92s pracy po załadowaniu `173.76 GB` RAM, `14 503` tok kontekstu, `25.5–32.8 tok/s`, `75–87.5%` MTP, wyładowany po TTL) ([`/Users/wojcio/Desktop/zagladamy_do_muzgu_GLM-5.3-Flash-oQ4e-mtp.md`](file:///Users/wojcio/Desktop/zagladamy_do_muzgu_GLM-5.3-Flash-oQ4e-mtp.md)).
* Utworzono skrypt [`omlx_bench.sh`](omlx_bench.sh) testujący w OpenCode wszystkie lokalne modele oMLX bez `[HDD]` z kontrolą zasobów i automatycznym wyładowaniem RAM pomiędzy modelami (`bench_results/` dodano do `.gitignore`).

### 2. Przebieg 17 modeli i diagnoza 3 błędów:
* W przebiegu `bench_results/20261113_091231` **12 modeli** zaliczyło **PASS** (m.in. `Qwen3.8-Flash-Next-oQ6e-mtp` **`66.8 tok/s`**, `flint-oQ8e` `53.7 tok/s` przy 10 turach/27 toolach, `Ornith-1.5-35B` `52.6 tok/s`, `Qwen3.8-Flash-Next-oQ5e-mtp` `46.2 tok/s`, `DeepSeek-V4-Flash-0731-MXFP4-MLX` `32.9 tok/s` i `89.7%` MTP, `Ternary-Bonsai-2-27B` `8.01 GB` RAM), a 2 osiągnęły limit `480s` (`Nanbeige4.3-33B-MLX-6bit`, natywny `Qwen3.8-27B-Uncensored-MLX`).
* **3 modele ze statusem `FAIL`:**
  1. **`MiniMax-M3-ConfigI-MLX`:** Krótki prompt (`198` tok.) przeszedł (`28.19 tok/s`), ale powyżej `4096` tokenów w `language.py` (`_MSA_SPARSE_DECODE_DEFAULT_MAX_DENSITY = 0.5`) uruchamia `_msa_prefill_attention` $\rightarrow$ `msa_sparse_attention_b1`, gdzie `_MSA_CSR_K1_STEEL_MMA` narzuca `threadgroup=(512, 1, 1)` ponad limit `384` dla Apple M2 Ultra (`applegpu_g14d`). Zgłoszono ze skryptem reprodukującym w **[`jundot/omlx#5233`](https://github.com/jundot/omlx/issues/5233)**.
  2. **`Qwen3.8-27B-Uncensored-MLX-SPLASH`:** W `Splash 1.6.0-m1` blokował heartbeat `/status` ponad 30s przez synchroniczną kompilację pipeline'ów Metal (`paperniuk/splash#62`). Po aktualizacji `/opt/homebrew/bin/splash-m1` do **`Splash 1.6.1-m1`** ponowny test w `omlx_bench.sh` (`bench_results/20261113_112348`) zakończył się wynikiem **PASS w `197.2s`** (4 tury, średnio **`69.2 tok/s`**, szczytowo **`91.2 tok/s`** w turze 2).
  3. **`Qwen3.8-27B-FP16_huzar_v1-SPLASH`:** Model źródłowy leży na HDD i posiada tensory nieskwantyzowane w `F16` zamiast `BF16` wymaganego przez `mlx-affine` Splasha (`source tensor type or shape does not match`). Dodano prefiks **`[HDD]`** w `model_settings*.json` i `opencode.json*`.

### 3. Usunięcie `GLM-5.3-Flash-oQ2e-mtp`:
* Z uwagi na świetne wyniki rodziny `Qwen3.8-Flash-Next` (`oQ5e`/`oQ6e`) oraz skłonność 2-bitowego `oQ2e` do zapętleń i gubienia warunków logicznych, model **`GLM-5.3-Flash-oQ2e-mtp`** został całkowicie usunięty z dysku SSD (**+103 GiB** wolnego miejsca) oraz ze wszystkich plików konfiguracyjnych oMLX (`26` modeli), Hermesa (`24` modele) i OpenCode (`26` modeli).

---

## 🛠️ 24. Aktualizacja do oMLX `0.8.0`, Splash `1.6.1-m1.1`, Weryfikacja Poprawki `MiniMax-M3` (`#5233`) i Archiwizacja `[HDD]` (20 Listopada 2026)

### 1. Weryfikacja silnika Splash `1.6.1-m1.1`:
- Zaktualizowano binary `/opt/homebrew/bin/splash-m1` z `1.6.1-m1` do wersji `1.6.1-m1.1`.
- Zaimplementowano poprawkę streamowania ekspertów MoE (`#63`/`#65`) oraz opcjonalny dwuchunkowy prefill GPU+ANE dla modeli 27B (`#64`).

### 2. Wdrożenie oMLX `0.8.0` (build `3789`):
- Zweryfikowano schemat `model_settings.json` (`SETTINGS_VERSION = 2`, 86 pól, 26 modeli) oraz `model_profiles.json`.
- Dodano parametr `integrations.splash_activations: "bf16"` (`#5337`) do `settings.json` i zsynchronizowano przez `./switch-variant.sh 1`.

### 3. Weryfikacja naprawy `MiniMax-M3-ConfigI-MLX` (`jundot/omlx#5233` / PR `#5239`):
- W oMLX 0.8.0 kernel weryfikuje limit grupy wątków Metal na architekturze `applegpu_g14d` i przy promptach >4096 tokenów automatycznie przełącza się na ścieżkę `masked sparse path`.
- Re-test w `omlx_bench.sh` (`bench_results/20261120_194439`) zakończył się sukcesem (**PASS**, `max_prompt=16376`, `25.1 tok/s` decode, `155.6 GB` RAM, 0 błędów Metal).
- Ze względu na obecność szybszych kolosów (`GLM-5.3-Flash-oQ4e-mtp` oraz `DeepSeek-V4-Flash-0731-MXFP4-MLX`), model `MiniMax-M3-ConfigI-MLX` (`155.61 GiB`) przeniesiono skryptem `./move_from_SSD_to_HDD.sh` na zewnętrzny dysk USB-C `/Volumes/Seagate_Expansion_Drive/LLM` z oznaczeniem `[HDD]`, odzyskując kolejne gigabajty na dysku SSD (**1108.8 GiB** wolnego miejsca).

---

## 🚀 25. Aktualizacja do oMLX `0.8.2`, Splash `1.7.0-m1` oraz Wdrożenie `Hy4-flash-oQ4h-mtp` i `Inkling-2-Mini-oQ4e-mtp` (21 Listopada 2026)

### 1. Splash `1.7.0-m1`:
- Zaktualizowano binary `/opt/homebrew/bin/splash-m1` do upstreamowego wydania `1.7.0-m1`.
- Nowości: automatyczna kalibracja dwuchunkowego prefillu GPU+ANE (`#66`), szybszy 4-bit MLX decode (`#69`/`#70`), INT8 cached states (~3× mniejsze zapotrzebowanie pamięci).

### 2. Nowe Modele:
1. **`Jundot/Hy4-flash-oQ4h-mtp`** (`123.6 GB` RAM, VLM, 512 eksp. top-16, innowacyjny format kwantyzacji `oQh`, Lightning MTP `81.9%` / `2.91 tok/cykl`, okno `256k` z natywnego `1M`). Wstępny pomiar: **`35.0 tok/s`** śr. (do **`42.9 tok/s`**) przy kontekście `75.6k`.
2. **`mlx-community/Inkling-2-Mini-oQ4e-mtp`** (`17.5 GB` RAM, VLM, 128 eksp. top-8, pętla `3× pass`, bundled DSpark `block=8 depth=7`, okno `256k` z natywnego `1M`). Wstępny pomiar w OpenCode: **PASS w `170.9s`** (`7` tur, `38.2 tok/s`, opis `4778 zn.`).
- Łączna liczba modeli w systemie wzrosła do **26 w Hermesie (28 w oMLX)**.

---

## 🏆 26. Wdrożenie `Inkling-Small-mxfp4` i Pełny Benchmark Wszystkich 19 Modeli SSD (`19/19 PASS`, 23 Listopada 2026)

### 1. Wdrożenie `mlx-community/Inkling-Small-mxfp4`:
- Model Thinking Machines Inkling 1 Small MoE VLM (`130.6 GB` RAM, 42 warstwy, 256 ekspertów top-6 aktywnych, natywne okno 1M ograniczone do 256k, sampling `temp: 1.0`, `top_p: 0.95`).
- Skonfigurowano w `model_settings*.json`, `config*.yaml` i `opencode.json*`, podnosząc stan biblioteki do **27 modeli w Hermesie (29 w oMLX)**.

### 2. Wyniki Wielkiego Benchmarku OpenCode (`omlx_bench.sh`, `bench_results/20261123_002131`):
- Przetestowano wszystkie 19 aktywnych modeli na SSD tym samym zadaniem repozytoryjnym (`describe the repo in this directory`, `--variant high --timeout 600`).
- **Wynik ogólny: 19/19 PASS, 0 błędów, 0 timeoutów, 0 powtórzonych wywołań narzędzi (`rep=0`)!**
- Liderzy prędkości dekodowania:
  * `Qwen3.8-27B-Uncensored-MLX-SPLASH`: **`72.9 tok/s`** (Splash 1.7.0-m1)
  * `Qwen3.8-Flash-Next-oQ6e-mtp`: **`64.2 tok/s`** (129.1s)
  * `Qwen3.8-Flash-Next-oQ5e-mtp`: **`61.0 tok/s`** (122.5s)
  * `flint-oQ8e`: **`60.6 tok/s`** (92.4s, 4157 zn.)
  * `UI-Venus-1.5-30B-A3B-qx86-hi-mlx`: **`54.7 tok/s`** (29.7s)
  * `Ornith-1.5-35B-A3B-Abliterated-MLX-BF16`: **`52.0 tok/s`** (70.9s)
- Nowe modele:
  * `Inkling-Small-mxfp4`: **PASS w 124.4s**, **`40.2 tok/s`**, `130.6 GB` RAM, 3 toole bez powtórzeń.
  * `Hy4-flash-oQ4h-mtp`: **PASS w 185.4s**, `32.6 tok/s`, MTP `78.5%`, `3741 zn.`
  * `Inkling-2-Mini-oQ4e-mtp`: **PASS w 160.8s**, `32.2 tok/s`, `15.7 GB` RAM, `3693 zn.`

---

## 🚀 27. Aktualizacja do oMLX `0.8.3` (build `3879`) & Splash `1.7.0-m1.1`, Migracja Schematu `v3` oraz Re-test `Hy4-flash` i `Inkling-2-Mini` (23 Listopada 2026)

### 1. Splash `1.7.0-m1.1`:
- Wdrożono hotfix `#75` w `/opt/homebrew/bin/splash-m1` (naprawa błędnych odpowiedzi na promptach 33–64 tokenów i po odtworzeniu prefix-cache).

### 2. Migracja oMLX do `SETTINGS_VERSION = 3`:
- Przemigrowano `model_settings*.json` do wersji 3 (`88` pól per model, obsługa LoRA `#5449`).
- Poprawki w oMLX 0.8.3:
  * `#5534`: Utrzymanie historii tur agenta po cache hit.
  * `#5476`: Wyeliminowanie wycieku tagów myślenia `<think>` do właściwej odpowiedzi.

### 3. Re-test w `omlx_bench.sh` (`bench_results/20261123_041242`):
- **`Hy4-flash-oQ4h-mtp`:** Poprawki `#5534` i `#5476` zadziałały w 100%. Jakość wzrosła z 3/10 do **10/10** (zero halucynacji, czysty kanał odpowiedzi, **PASS w 181.7s**, **`35.7 tok/s`**, akceptacja MTP aż **`84.9% (2.96 tok/cykl)`**, `3505 zn.` wyczerpującego raportu).
- **`Inkling-2-Mini-oQ4e-mtp`:** Znakomita optymalizacja czasu — skrócenie z `160.8s` do **`112.4s` (-30% czasu)** i wzrost prędkości z `32.2` do **`41.2 tok/s` (+28% decode)**, **PASS** z tabelarycznym podsumowaniem (`3545 zn.`, `15.65 GB` RAM).

---

## 🔒 28. Usunięcie Sekretów z Publicznych Repozytoriów i Rotacja Klucza oMLX API (23 Listopada 2026)

### 1. Audyt i czyszczenie Git:
- Usunięto śledzenie pliku `.env` w obu powiązanych repozytoriach (`omlx_hermes_setup` oraz `open_code_config`): `git rm --cached .env` i dopisano `.env` do `.gitignore`.
- Utworzono wersjonowany szablon `.env.example` z placeholderami (`OMLX_API_KEY=your_secret_omlx_api_key_here`).
- Zastąpiono jawne klucze placeholderami w śledzonym pliku `settings.json`.
- Zabezpieczono skrypt `switch-variant.sh` (zachowuje lokalne klucze `auth.api_key` / `auth.secret_key` z `~/.omlx/settings.json` podczas synchronizacji) oraz `move_from_SSD_to_HDD.py` (dynamiczne pobieranie klucza ze zmiennych środowiskowych lub `~/.omlx/settings.json`).

### 2. Rotacja kluczy i weryfikacja API:
- Wygenerowano nowy, kryptograficznie bezpieczny zestaw kluczy `api_key` i `secret_key` w plikach lokalnych (`~/.omlx/settings.json`, `~/.hermes/.env`, `.env`, `~/.config/opencode/opencode.json*`).
- Zrestartowano `oMLX.app`.
- Potwierdzono poprawne uwierzytelnianie:
  * Zapytanie z nowym kluczem: `HTTP 200 OK`.
  * Zapytanie ze starym kluczem: `HTTP 401 Unauthorized`.
- Weryfikacja repozytorium: `0` wycieków sekretów w plikach śledzonych przez git w obu projektach.




