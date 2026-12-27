# oMLX & Hermes Setup

Zestaw zoptymalizowanych konfiguracji dla **oMLX 0.8.9** (build `4515`, Apple **MLX 0.32.5**, `mlx-lm`, `mlx-vlm`, `transformers 5.25`, sufit pamięci **186 GB RAM**), **Splash M1 1.9.2-m1** (`SplashControl v1.41.0`, port `:8001`), **Hermes Agent v1.1.0** (schemat `v61`, lokalne STT `large-v3-turbo` PL) oraz **OpenCode CLI v2.6.7** z precyzyjnie dobranymi oknami kontekstu (`max_context` do **1M**), limitami wyjściowymi (`max_tokens`), akceleracją sprzętową (**Splash M1 1.9.2-m1**, **DFlash2**, **Lightning MTP**, **DSpark**, **oQh v2 Trellis**, **LoopCD**, **Fused MoE & GDN/KDA**, **Affine `hc_fused`**, **FP16 Activation Recast**) oraz parametrami próbkowania (`temperature`, `top_p`, `top_k`, `repetition_penalty`, `min_p`, `presence_penalty`) dla **30 modeli oMLX + 1 uniwersalnego `splash/default` w Hermesie (`32` modele w oMLX / OpenCode)** na Apple Silicon (M2 Ultra / MLX).

---

## 🏆 Nowy Lider Konfiguracji: `Qwen4-35B-A3B-oQ8e-mtp` (Lokalny Kontekst **1 048 576 / 1M**)

W grudniowym wieloetapowym benchmarku [`omlx_bench.sh --stages all`](omlx_bench.sh) (`oMLX 0.8.5` build `4100`, `--variant high --timeout 300`, `bench_results/20261204_233027`) nowym **absolutnym liderem całej konfiguracji** — zarówno pod względem szybkości, jakości agentowej, jak i pracy na gigantycznym lokalnym kontekście — został **`mlx-community/Qwen4-35B-A3B-oQ8e-mtp`**:

| Parametr | Wartość zweryfikowana na Mac Studio M2 Ultra (192 GB) |
| :--- | :--- |
| **Wynik benchmarku `--stages all`** | **4/4 PASS** w **`406.1s`** *(pierwszy przetestowany model zdający wszystkie 4 etapy, w tym trudny SAT-solver `bugfix_dpll`!)* |
| **Prędkość generowania (decode)** | **`103.4 tok/s`** śr. / **`147.8 tok/s`** szczyt (`refactor_tree`: **`125.0 tok/s`**, `bugfix_dpll` @47k: **`100.8 tok/s`**, szczyt **`130.4 tok/s`** @43.2k) |
| **Akceleracja `DFlash2` + FP16** | `oMLX 0.8.6rc1` + `RadixArk/Qwen4-35B-A3B-Dflash2`: **4/4 PASS** w **`401.4s`** (`2.83 tok/cykl`, `bugfix_fs` `25.5s`!); z Lightning MTP (`0.8.5`): `75.4%` (`2.51`, szczyt `5.57 tok/cykl`), `activation_fp16_enabled: true` |
| **Lokalne okno kontekstu (1M)** | **`1 048 576` tokenów (1M)** aktywne 1:1 w oMLX, Hermesie i OpenCode (`max_tokens: 32 768`) |
| **Budżet pamięci RAM przy pełnym 1M** | **`57.94 GB`** wagi 8-bit `oQ8e` (z pełną tablicą N-gram 23 GB w RAM) + **`~10–12 GiB`** KV cache @1M *(tylko **10 z 40 warstw** używa KVCache + 8-bit TurboQuant KV!)* = **`~70 GB` łącznie** z `186 GB` sufitu (**>105 GB zapasu!**) |
| **Szybki start CLI** | `hermes -m Qwen4-35B-A3B-oQ8e-mtp` / w OpenCode: `omlx/Qwen4-35B-A3B-oQ8e-mtp` *(na samej górze listy `/models`)* |

> [!NOTE]
> Domyślnym modelem startowym Hermesa pozostaje na razie sprawdzony **`Qwen3.8-Flash-Next-oQ5e-mtp`** (`is_default: true`), natomiast **`Qwen4-35B-A3B-oQ8e-mtp`** jest ustawiony na samej górze list i stanowi rekomendowany wybór nr 1 do dużych projektów, analizy całych repozytoriów oraz pracy na kontekście do **1 miliona tokenów lokalnie** (w OpenCode v2.4.5 jest domyślnym agentem `build` w 100% offline workflow `Plan (oQ6e) → Build (Qwen4)`).
>
> 📄 **Pełny raport wydajności i test E2E 100% offline:** 👉 **[Case Study: Qwen4 na oMLX (Qwen4.md)](Qwen4.md)**

---

## 📖 Pełna dokumentacja i Przewodnik Użytkownika

Szczegółowy opis wszystkich **30 modeli oMLX + 1 `splash/default` w Hermesie (`32` w oMLX / OpenCode)** — w tym aktualnych rodzin (po grudniowym czyszczeniu HDD):
- **`Muse-Glimmer-1.5-30B-oQ6e`** *(Meta Dense 30B/1M VLM + `DFlash2`!)* — `merge-pt` 6-bit iMatrix (`29.24 GB` RAM z `kaisers/Muse-Glimmer-1.5-30B-DFlash2-MLX-4bit`, 8-bit `lm_head`, `1M`, VLM, dedykowane kernele M1–M4 w `oMLX 0.8.9` `#6913`): **`60.0–63.6 tok/s`** (`2.55–2.73×` szybciej vs bez draftera, `5.23–5.41 tok/cykl`, TTFT `0.23–0.47s`),
- **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** *(Mistral 5 Nano 95B/1M!)* — wspólny model Mistral + NVIDIA (95.2B MoE / 6.7B akt., MXFP4, **`54.6 GB` RAM**, okno **`1M`**, VLM, PL, Lightning MTP `74.6% / 2.91 tok/cykl`): **`84.0–96.1 tok/s`** na `oMLX 0.8.8/0.8.9` (`#6729`, `#6834`), TTFT `0.02–0.33s`, oraz bezstratny wariant Uncensored **`NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP`** (`63.4 GB` RAM, BF16 dense/attention/lm_head/Vision/MTP, `30.1–30.6 tok/s`),
- **Rodzina `Qwen4-35B-A3B` (`1M` kontekstu + `incoai/Qwen4-35B-A3B-DFlash2` — 5 modeli w oMLX, w tym 4 w Splashu `:8001`):**
  - **`Qwen4-35B-A3B-oQ8e-mtp`** *(LIDER 1M!)* — oficjalny 8-bit `oQ8e` MoE VLM (`57.8 GiB` dysk / `57.9 GB` RAM z N-gram PLE, **4/4 PASS** w `--stages all` `401.4s`, szczyt **`156.5 tok/s`**),
  - **`Swift-Qwen4-35B-A3B-MLX-8bit`** *(`-56.6%` `<think>`!)* — `ukisai` post-training 8-bit VLM (`57.4 GiB` dysk / `57.6 GB` RAM, tylko w oMLX): **`1.85×` szybszy** w kodowaniu (`7.34s` vs `13.59s`) i **`185.0 tok/s`** na JSON-ie faktury (`1.45s`),
  - **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** — pełny 8-bit `oQ8e` Abliterated VLM (`57.8 GiB` dysk / `58.6 GB` RAM): TTFT **`0.23s`**, decode **`147.2 tok/s`** (w Splash Looped `T=3`: **4/4 PASS**, `83–101 tok/s`),
  - **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(REKORD PRĘDKOŚCI **`178.4 tok/s`**!)* — 4-bit `oQ4e` Uncensored VLM (`32.8 GiB` dysk / `34.0 GB` RAM w oMLX / ~`20 GB` w Splashu), **3/3 PASS** w `141.2s` (`bugfix_fs` **`19.9s`**!), domyślny model startowy Splasha `:8001`,
  - **`Qwen4-35B-A3B-abliterated-MLX-43GB`** (`orcarouter`, **mieszany 4/5/6/8-bit**, **bez wizji**, `40.1 GiB` dysk / `41.7 GB` RAM): **3/3 PASS** w najszybszym czasie łącznym **`140.1s`** (tylko `11` tur, `81.9–105.6 tok/s`),
- **Specjalistyczne OCR / GUI / Decision:** **`GLM-OCR-8bit`** (`1.51 GB` RAM, **`221.1 tok/s`**, `128k`), **`Unlimited-OCR-2-8bit`** (`3.72 GB` RAM, **`170.1 tok/s`**, TTFT `0.25s`, `128k`, `<PAGE><BLOCK>`), **`granite-docling-v2-2b-mlx`** (`2.85 GB` RAM, `49.9 tok/s`), **`UI-Venus-1.5-30B-A3B-qx86-hi-mlx`** (`30 GB`, `54.7 tok/s`), **`offstage-macos-cua-v2-8b-mlx-8bit`** (`9.26 GB` RAM, `61.6 tok/s`, macOS GUI grounding), **`kev-9b-8bit`** (`8.99 GB` RAM, klasyfikator `Qwen3.5-9B`, `256k`, `temperature: 0.0`),
- **Szybkie modele hybrydowe & lekkie:** **`Qwen3.8-Flash-Next-oQ5e-mtp`** (~119.9 GB, domyślny w Hermesie, **67.5–97 tok/s**), **`Qwen3.8-Flash-Next-oQ6e-mtp`** (6-bit, ~141.1 GB, agent `plan` w OpenCode, **60.3–100.3 tok/s**), **`Inkling-2-Mini-oQ4e-mtp`** (`16.3 GB` RAM, natywny `DFlash2`, **3/3 PASS**, **`64.5 tok/s`**) + **`-SPLASH`** (`23.1 GB`, **`97.9 tok/s`**), **`gemma-4-12B-it-oQ8e-mtp`** (Any-to-Any VLM/Audio, 13.0 GB, **51.4–68.4 tok/s**), **`Ternary-Bonsai-2.5-27B-mlx-2bit`** (`8.26 GB` RAM, 2-bit Hadamard VLM, `30.1 tok/s`), **`Qwen3.8-27B-Uncensored-MLX`** / **`-SPLASH`** (`80.5 tok/s` śr. / **`118.0 tok/s`** szczyt, kompresor Wariantu 2),
- **Kolos 320B na SSD:** **`GLM-5.3-Flash-oQ4e-mtp`** (320B MoE / 18B akt., `174.7 GB` w RAM + **`incoai/GLM-5.3-Flash-DFlash2`**, `86.6–92.9%` / `3.57–4.29 tok/cykl`, TTFT `0.16–0.22s`, **`33.1–40.8 tok/s`**),
- **8 modeli zarchiwizowanych na zewnętrznym dysku USB-C `[HDD]` (`/Volumes/Seagate_Expansion_Drive/LLM`):** `DeepSeek-V4-Flash-0731-MXFP4-MLX`, `ERNIE-5.5-Flash-Preview`, `Hy4-flash-oQ4h-mtp`, `Inkling-Small-mxfp4`, `MiniMax-M3-ConfigI-MLX`, `Laguna-S-2.1-MLX-8bit`, `flint-v1.1-MLX-8bit` oraz (tylko w oMLX/OpenCode) `Qwen3.8-27B-FP16_huzar_v1` / `-SPLASH` — znajdziesz w plikach:

👉 **[Case Study: Qwen4 na oMLX i Splash — 1M Kontekstu & Offline Plan→Build (Qwen4.md)](Qwen4.md)**  
👉 **[Przewodnik Użytkownika & Use Cases dla 7 Ról (HowTo_JakUzywac.md)](HowTo_JakUzywac.md)**  
👉 **[Konfiguracja Techniczna Modeli & Hugging Face (konfiguracja-modeli.md)](konfiguracja-modeli.md)**

---

## 🚀 Nowości i optymalizacje w oMLX 0.8.9 & Splash 1.9.2-m1

Konfiguracja jest w 100% zgodna z **oMLX `0.8.9`** (build `4515`, schemat `SETTINGS_VERSION = 3`), **Hermes Agent `v1.1.0`** (schemat `v61`, `multiplex_profiles: true`, `voice.auto_tts: true`), **OpenCode CLI `v2.6.7`** oraz silnikiem **Splash M1 `1.9.2-m1`** + **`SplashControl v1.41.0`** i automatycznie wykorzystuje najnowsze usprawnienia:
- **`oMLX 0.8.9` (build `4515`) + `DFlash2` dla `Muse-Glimmer`, `GLM-5.3` i `Qwen4`:** Dedykowane kernele M1–M4 dla `Muse-Glimmer` DFlash (`#6913` — `2.55–2.73×` szybciej → **`60.0–63.6 tok/s`**), `incoai/GLM-5.3-Flash-DFlash2` (`+18–20%` → **`33.1–40.8 tok/s`** na 320B MoE), szybkie kernele `NemoChonk` (`#6729/#6834` → **`84.0–96.1 tok/s`**), długokontekstowy `incoai/Qwen4-35B-A3B-DFlash2` (szczyt **`156.5 tok/s`** na `oQ8e` / **`178.4 tok/s`** na `Uncensored-oQ4e` / **`185.0 tok/s`** na `Swift-8bit`) oraz `-7.2 GB` RAM na 256K Qwen4 (`#6867`).
- **Splash M1 `1.9.2-m1` & `SplashControl v1.41.0` (`paperniuk/splash` + `vlewin/splash-control`):** Pełne wsparcie `Qwen4-35B-A3B` (`1M`, `Looped T=3`, `DFlash2`, adaptery LoRA `qwen4-hermes` / `qwen4-opencode`), kernele column-tile dla AF5/AF6/AF8 (`+23–37%` dla 8-bit Qwen4 na M2 Ultra), fix `#177` (stabilny decode na 192 GB RAM), wsparcie `Muse-Glimmer-1.5-30B` z ANE + 4-bit KV oraz auto-restart i telemetria `ready=up` w `SplashControl`.
- **Akceleracja `activation_fp16_enabled: true`, TurboQuant KV 8-bit i `attn_fused`:** Na M2 Ultra przełączenie liści `bfloat16 -> float16` odblokowuje natywne ścieżki FP16 i stabilne okno `1M` w `~70 GB` RAM (dla Qwen 4: tylko 10/40 warstw KVCache + 8-bit KV), przy pełnym współdzieleniu prompt cache'u między turami Hermesa i ochronie `incomplete_tool_call`.

---

## ⚡ Warianty Architektury

Repozytorium udostępnia dwa gotowe warianty konfiguracji:

1. **Wariant 1 (Domyślny & Rekomendowany): `Zero-Swap Dynamic` (Kompresor = Model Sesji)**
   - Model główny: `Qwen3.8-Flash-Next-oQ5e-mtp` (domyślny) lub **lider 1M `Qwen4-35B-A3B-oQ8e-mtp`** / **`Swift-Qwen4-35B-A3B-MLX-8bit`** / odcenzurowane **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** / **`Qwen4-35B-A3B-abliterated-MLX-43GB`** / **`Uncensored-oQ4e-mtp`** oraz dowolny z **30 modeli oMLX w Hermesie** (`32` w oMLX, m.in. `NemoChonk-Nano`, `Muse-Glimmer`, `GLM-5.3-Flash`, `Inkling-2-Mini`, `gemma-4-12B`, OCR v2 `GLM-OCR-8bit`/`Unlimited-OCR-2-8bit`, `offstage-macos-cua-v2`, `kev-9b-8bit` + 8 modeli `[HDD]`)
   - Kompresor: **Dynamiczny** (`auxiliary.compression.provider: auto`, `model: ''`) — zawsze kompresuje ten model, z którym aktualnie prowadzona jest rozmowa.
   - *Brak opóźnień związanych z przełączaniem modeli w pamięci RAM (0s swap latency) dla wszystkich 30 modeli.*

2. **Wariant 2: `Dual-Model Resident` (Dedykowany Szybki Kompresor 27B)**
   - Model główny: `Qwen3.8-Flash-Next-oQ5e-mtp` (256k) lub `Qwen4-35B-A3B-oQ8e-mtp` (1M)
   - Kompresor: `Qwen3.8-27B-Uncensored-MLX-SPLASH` (256k, ~15 GB w RAM, `is_pinned: true`, silnik **Splash 1.9.2-m1**)
   - *Ultraszybki (**80.5 tok/s** śr. / do **118.0 tok/s** decode na Splash M1), dedykowany model Splash z podziałem GPU/ANE (share 0.26), off-loop kompilacją Metal i akceleracją DFlash2 (3.6–5.8 tok/cykl) do podsumowań kontekstu współistniejący z modelem głównym.*

### 🛠️ Instalacja nowego środowiska od zera: `install.sh`

Na świeżym komputerze Mac (Apple Silicon) lub przy migracji na nowy dysk skrypt [`./install.sh`](install.sh) instaluje cały stack (**Splash / Splash M1**, **SplashControl GUI :8001**, **oMLX :8000**, **Hermes Agent**, **OpenCode**, **Cherry Studio**), pyta o katalog modeli, proponuje **TOP 5 modeli pokrywających wszystkie 7 ról z [`HowTo_JakUzywac.md`](HowTo_JakUzywac.md)** (z auto-dopasowaniem do ilości RAM i automatycznym pobraniem draftera `incoai` + adaptera `Looped-Qwen4` `T=3`) oraz konfiguruje wszystkie 5 narzędzi (w tym providery `oMLX :8000` i `Splash :8001` w Hermesie, OpenCode i Cherry Studio):

```bash
# Pełny kreator interaktywny (tylko na nowym środowisku):
./install.sh

# Bezpieczny podgląd planu bez zmian na dysku:
./install.sh --dry-run
```

### 🔄 Szybkie przełączanie wariantów:

```bash
# Przełączenie na Wariant 1 (rekomendowany, dynamiczny kompresor sesji):
./switch-variant.sh 1

# Przełączenie na Wariant 2 (dedykowany kompresor 27B):
./switch-variant.sh 2

# Wymuszenie trybu zdalnego (IP z pliku .env):
./switch-variant.sh 1 --remote

# Wymuszenie trybu lokalnego:
./switch-variant.sh 1 --local
```

### 🔁 Tryb `Looped-Qwen4` (`T=3` / 72 warstwy) na osobnym porcie `8001` (`Splash 1.9.2-m1` + `SplashControl v1.41.0` GUI)

W katalogu Splasha (`~/Library/Application Support/Splash/models/`) zarejestrowane są **4 warianty `Qwen4-35B-A3B`** gotowe do pracy w 100% offline z adapterem **`sliderforthewin/Looped-Qwen4-35B-A3B`** (`qwen4-t3` = 3 przejścia środkowych warstw `L12..27`, czyli 72 efektywne warstwy, `qwen4-t2` także dostępny), drafterem `incoai/Qwen4-35B-A3B-DFlash2` oraz opcjonalnymi adapterami **LoRA** (`~/lora/qwen4-hermes` i `~/lora/qwen4-opencode`, `r=32`, `alpha=64`):

| Model w Splashu (`:8001`) | Kwantyzacja (dokładna) | Dysk | RAM (Splash) | Wizja (VLM) | Cenzura | Charakterystyka i różnice |
| :--- | :--- | ---: | ---: | :---: | :---: | :--- |
| **`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(domyślny / aktywny)* | **4-bit (`oQ4e`)** *(base 4-bit `gs=64` + 624 warstwy 8-bit)* | `32.8 GiB` | ~`20 GB` | **Tak** | Uncensored | Najlżejszy i najszybszy wariant z pełną obsługą obrazów/PDF (`89.7–150.5 tok/s` w `T=3`); domyślny model startowy SplashControl (z `qwen4-t3` + LoRA `qwen4-hermes`). |
| **`mlx-community/Qwen4-35B-A3B-oQ8e-mtp`** | **Pełny 8-bit (`oQ8e`)** *(base 8-bit `gs=64`, 389 nadpisań 8-bit)* | `57.8 GiB` | ~`35 GB` | **Tak** | Oficjalny | **Czyste, nienaruszone wagi Alibaby** (zero ingerencji abliteracji); maksymalna wierność logiczna i kodowa (`91.1 tok/s` w `T=3`). |
| **`mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | **Pełny 8-bit (`oQ8e`)** *(identyczna kwantyzacja jak wyżej: 389 nadpisań 8-bit)* | `57.8 GiB` | ~`35 GB` | **Tak** | Abliterated (uncensored) | **Technicznie identyczny z oficjalnym `oQ8e`** (ten sam rozmiar, MTP i VLM) — jedyną różnicą jest abliteracja wag przez Huihui-AI usuwająca odmowy (**4/4 PASS** w `T=3`, `83–101 tok/s`). |
| **`orcarouter/Qwen4-35B-A3B-abliterated-MLX`** *(`43GB`)* | **Mieszany 4/5/6/8-bit** *(NIE pełny Q8: base 4-bit + `484× 8-bit`, `122× 6-bit`, `16× 5-bit`)* | `40.1 GiB` | ~`26 GB` | **Nie** (`--language-only`) | Abliterated (uncensored) | **Lżejszy o ~18 GiB niż pełne Q8** i **wyłącznie tekstowy** (brak enkodera obrazu/PDF); najbardziej zwięzły w benchmarkach (`94.4 tok/s` w `T=3`). |

> [!NOTE]
> **Dodatkowe modele powiązane (poza SplashControl `:8001`, w oMLX `:8000`):**
> - **`ukisai/Swift-Qwen4-35B-A3B-MLX-8bit`** (`57.4 GiB`, pełny 8-bit VLM, cenzurowany) — piąty wariant Qwen 4 zainstalowany w oMLX (niezarejestrowany w Splashu), dotrenowany pod krótsze rozumowanie (`-25%` do `-57%` tokenów `<think>`, `1.85×` szybszy w kodowaniu).
> - **3 profile `external_engine: "splash"` w oMLX (`~/.omlx/model_settings.json`):** `Inkling-2-Mini-oQ4e-mtp-SPLASH`, `Qwen3.8-27B-Uncensored-MLX-SPLASH` (kompresor Wariantu 2) oraz `[HDD] Qwen3.8-27B-FP16_huzar_v1-SPLASH`.

```bash
# Uruchomienie wybranego wariantu Looped-Qwen4 na porcie 8001 (domyślnie: uncensored-4bit ~20 GB RAM):
./run-looped-qwen4.sh                   # dsif2012 4-bit Uncensored (~20 GB RAM, VLM) [domyślny]
./run-looped-qwen4.sh official          # Qwen4-35B-A3B-oQ8e-mtp (pełny 8-bit, oficjalny, VLM)
./run-looped-qwen4.sh huihui            # Huihui 8-bit Abliterated (pełny 8-bit, uncensored, VLM)
./run-looped-qwen4.sh 43gb              # orcarouter 4/5/6/8-bit abliterated (--language-only, bez wizji)

# Status i zatrzymanie:
./run-looped-qwen4.sh status
./run-looped-qwen4.sh stop
```

- **GUI `SplashControl` (`/Applications/Splash.app`, `v1.41.0`):** Skonfigurowane na port **`8001`**, silnik `/opt/homebrew/bin/splash-m1` (`1.9.2-m1`), `maxContext: 1M`, `maxMemory: 128G`, `maxCacheDisk: 64G`, `kvFormat: int8`, `strictThinking: on`, `reasoningEffort: max`, `loopAdapterEnabled: true` (`qwen4-t3`), `loraAdapter: ~/lora/qwen4-hermes` (dostępny też `~/lora/qwen4-opencode`), `--offline` oraz wszystkie 4 modele zarejestrowane w `~/Library/Application Support/Splash/models/` (`models=4`) — obsługuje bezpośredni start z GUI i podgląd live (`adopted_external`) instancji `./run-looped-qwen4.sh`.
- **Bezpieczny dostęp zdalny (wyłącznie Tailscale, ZERO ekspozycji w LAN):** `Splash` pozostaje zbindowany wyłącznie do `127.0.0.1:8001` (brak nasłuchu w LAN/Wi-Fi), a zdalne urządzenia w sieci Tailscale łączą się z `http://100.123.37.101:8001/v1` przez trwały tunel `tailscale serve --bg --tcp 8001 tcp://127.0.0.1:8001` (wyłączenie: `tailscale serve --tcp=8001 off`) oraz `allowedHost` w `SplashControl` / auto-detekcję `--allowed-host` w `./run-looped-qwen4.sh`.
- **Hermes Agent (`providers.splash`):** Jeden uniwersalny wpis **`default`** („Qwen 4 Looped”, `http://127.0.0.1:8001/v1`, okno `1M`, automatyczna podmiana na IP Tailscale w `./switch-variant.sh --remote`), np. `hermes --provider splash -m default` — zawsze trafia w aktualnie załadowany model w `SplashControl`.
- **OpenCode CLI (`splash_loop/default`) & Cherry Studio (`Splash :8001` → `Qwen 4 Looped`):** Jeden uniwersalny wpis **`default`** (`http://127.0.0.1:8001/v1`) obok pełnej listy **32 modeli `omlx/*`** (`http://127.0.0.1:8000/v1`).

### 📦 Zarządzanie Przestrzenią Dyskową: `move_from_SSD_to_HDD.sh`

Gdy szybki dysk SSD zapełnia się nowymi modelami, skrypt `./move_from_SSD_to_HDD.sh` pozwala na inteligentne wykrycie i przeniesienie nieużywanych modeli na zewnętrzny dysk USB-C (`/Volumes/Seagate_Expansion_Drive/LLM`):

```bash
# Podgląd modeli kwalifikujących się do przeniesienia (dry-run, próg 14 dni):
./move_from_SSD_to_HDD.sh --check

# Wyszukanie modeli nieużywanych od 30 dni:
./move_from_SSD_to_HDD.sh --days 30 --check

# Interaktywne przenoszenie wybranych modeli z automatycznym tworzeniem dowiązań i aktualizacją oMLX:
./move_from_SSD_to_HDD.sh
```

- **Agregacja aktywności:** Bada logi serwera `server.log*`, bazę sesji SQLite Hermesa `state.db` oraz metadane plików.
- **Ochrona krytycznych modeli:** Automatycznie blokuje przypadkowe przeniesienie modelu domyślnego (`is_default`) oraz przypiętego kompresora (`is_pinned`).
- **Zerokosztowe dowiązania:** Tworzy symlinki na SSD, dodaje oznaczenie `[HDD]` w konfiguracji modeli i przeładowuje rejestr oMLX przez API.

### 🌐 Automatyczna Detekcja oMLX (Lokalny vs Zdalny Serwer)

Skrypt `./switch-variant.sh` automatycznie sprawdza, czy oMLX jest zainstalowany na bieżącej maszynie:
1. **Lokalny oMLX wykryty:** Konfiguruje Hermesa na `http://127.0.0.1:8000/v1` oraz synchronizuje pliki konfiguracyjne do `~/.omlx/`.
2. **Brak lokalnego oMLX:** Automatycznie przełącza Hermesa na zdalny serwer oMLX, pobierając adres IP z pliku `.env` (domyślnie `100.123.37.101` – prywatny serwer właściciela repozytorium dostępny via **Tailscale VPN**). Pomija katalog `~/.omlx/`.

> [!TIP]
> **Posiadasz własny serwer oMLX?**  
> Zmodyfikuj plik `.env`, wpisując własne IP serwera (`OMLX_IP=...`) oraz klucz (`OMLX_API_KEY=...`).

---

## 📁 Zawartość repozytorium

- **[`hermes_profiles/`](hermes_profiles/README.md)** – Wersjonowane profile Hermes Agent (**5 profili**: `Developer`, `research`, `ops`, `office`, `assistant`: `SOUL.md`, `profile.yaml`, skrypty i skille) wraz ze skryptem przenośnej instalacji [`hermes_profiles/install_profiles.sh`](hermes_profiles/install_profiles.sh) na nowe maszyny.
- **[`Qwen4.md`](Qwen4.md)** – Case study **„Qwen4 na oMLX”**: budżet RAM dla lokalnego okna `1M`, wyniki `--stages all` (`4/4 PASS`) oraz pilotaż 100% offline `Plan (oQ6e) → Build (Qwen4)` w OpenCode `v2.4.5` (`16.4s` swap LRU, szczyt **`153.9 tok/s`**).
- **[`HowTo_JakUzywac.md`](HowTo_JakUzywac.md)** – Praktyczny przewodnik jak uruchamiać Hermesa oraz dobór modeli pod kątem 7 ról zawodowych i użytkowych.
- **[`konfiguracja-modeli.md`](konfiguracja-modeli.md)** – Kompletna dokumentacja techniczna **30 modeli oMLX + 1 `splash/default` w Hermesie (`32` w oMLX)**, szczegółowe porównanie 4 modeli w Splashu (`:8001`), linki Hugging Face oraz wyniki wieloetapowych benchmarków.
- **[`config.yaml`](config.yaml)** – Aktywna konfiguracja agenta Hermes (domyślnie Wariant 1).
- **[`config.variant1-single-model.yaml`](config.variant1-single-model.yaml)** – Konfiguracja Hermesa dla Wariantu 1 (kompresor dynamiczny).
- **[`config.variant2-dual-model.yaml`](config.variant2-dual-model.yaml)** – Konfiguracja Hermesa dla Wariantu 2 (kompresor 27B).
- **[`model_settings.json`](model_settings.json)** – Aktywny rejestr modeli w oMLX.
- **[`model_settings.variant1-single-model.json`](model_settings.variant1-single-model.json)** – Ustawienia modeli dla Wariantu 1.
- **[`model_settings.variant2-dual-model.json`](model_settings.variant2-dual-model.json)** – Ustawienia modeli dla Wariantu 2 (`Qwen 27B` przypięty w RAM).
- **[`model_profiles.json`](model_profiles.json)** – Dedykowane profile wykonawcze (`work`, `turbo`, `setup`).
- **[`settings.json`](settings.json)** – Globalne parametry serwera oMLX oraz domyślny sampling.
- **[`switch-variant.sh`](switch-variant.sh)** – Skrypt bash do automatycznego przełączania wariantów.
- **[`move_from_SSD_to_HDD.sh`](move_from_SSD_to_HDD.sh)** – Skrypt audytu użycia i bezpiecznej migracji nieużywanych modeli z SSD na zewnętrzny HDD Seagate.
- **[`move_from_SSD_to_HDD.py`](move_from_SSD_to_HDD.py)** – Silnik analityczno-migracyjny skryptu (agregacja logów oMLX, SQLite Hermesa, obsługa transferu i symlinków).
- **[`launchd/omlx-single-model-guard.py`](launchd/omlx-single-model-guard.py)** – Watchdog `launchd` (co **15s**): pilnuje pojedynczego modelu w RAM, w trybie **Heavy-Model RAM Guard (`>= 155 GiB`)** automatycznie wyładowuje/zamyka Splash (`:8001`) oraz aplikacje GUI poza allowlistą (`Tailscale`, `Wispr Flow`, `Caffeine`, `LuLu`, `Maccy`, `BetterDisplay`, `Stats`, `Rectangle`, `oMLX`, `Wave`, `iTerm2`, `Ghostty`, `Terminal`), przywracając `Splash.app` po wyładowaniu giganta (`--heavy-guard-dry-run` / `--heavy-guard-simulate`), pilnuje konfiguracji `SplashControl` (`--check-splash-guard`) oraz co 6h automatycznie usuwa bloki SSD cache (`~/.omlx/cache`) starsze niż **7 dni** (`--prune-cache-dry-run` / `--prune-cache-now`).
- **[`omlx_bench.sh`](omlx_bench.sh)** – Wieloetapowy benchmark lokalnych modeli OpenCode/oMLX bez prefiksu `[HDD]` (`--stages repo|canitedit|all`): opis repozytorium (`repo`) oraz 3 deterministyczne zadania kodowania/refaktoringu z HF `nuprl/CanItEdit` (`refactor_tree`, `bugfix_fs`, `bugfix_dpll`) weryfikowane ukrytymi testami jednostkowymi z zapisem macierzy `SUMMARY.md`.
- **[`bench_tasks/canitedit/`](bench_tasks/canitedit/)** – Zamrożone, jednoznaczne zadania pure-stdlib z Hugging Face `nuprl/CanItEdit` (kod bazowy, instrukcja i ukryte testy).
