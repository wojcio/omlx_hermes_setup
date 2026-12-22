# oMLX & Hermes Setup

Zestaw zoptymalizowanych konfiguracji dla **oMLX 0.8.8** (Apple **MLX 0.32.5**, `mlx-lm`, `mlx-vlm`, `transformers 5.25`, sufit pamięci **186 GB RAM**) oraz **Hermes Agent v1.0.8** (schemat `v60`, lokalne STT `large-v3-turbo` PL) z precyzyjnie dobranymi oknami kontekstu (`max_context` do **512k/1M**), limitami wyjściowymi (`max_tokens`), akceleracją sprzętową (**Splash M1 1.8.2-m1.1**, **DFlash2**, **Lightning MTP**, **DSpark**, **oQh v2 Trellis**, **LoopCD**, **Fused MoE & GDN/KDA**, **Affine `hc_fused`**, **FP16 Activation Recast**) oraz parametrami próbkowania (`temperature`, `top_p`, `top_k`, `repetition_penalty`, `min_p`, `presence_penalty`) dla **29 modeli w Hermesie (31 w oMLX)** na Apple Silicon (M2 Ultra / MLX).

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

Szczegółowy opis wszystkich **29 modeli w Hermesie (31 w oMLX)** — w tym nowych rodzin:
- **`Muse-Glimmer-1.5-30B-oQ6e`** *(NOWOŚĆ — Meta Dense 30B/1M VLM!)* — `merge-pt` 6-bit iMatrix (`25.43 GB` RAM, 8-bit `lm_head`, `1M`, VLM, natywny parser `muse_glimmer` w `oMLX 0.8.7`, ładowanie `8.19s`, `22.1–23.0 tok/s` bez draftera — gotowy pod przyszłe DFlash2 / `Splash 1.9.0-m1`),
- **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** *(NOWOŚĆ — Mistral 5 Nano 95B/1M!)* — wspólny model Mistral + NVIDIA (95.2B MoE / 6.7B akt., MXFP4, **`54.6 GB` RAM**, okno **`1M`**, VLM, PL, Lightning MTP `74.6% / 2.91 tok/cykl`): **`84.0–96.1 tok/s`** na `oMLX 0.8.8` (nowe kernele M1–M4 `#6729`, `+35.7%` vs `0.8.7`!), TTFT `0.02–0.33s`, Intelligence Index `35.7` (wyżej niż `Qwen3.8-Flash-Next` przy połowie RAM-u),
- **`Qwen4-35B-A3B-oQ8e-mtp`** *(LIDER 1M!)* — oficjalny **Qwen 4 MoE VLM** (35B / 3B akt., 256 eksp. top-8, pełne okno **`1M` tokenów** — tylko 10/40 warstw KVCache, ~`70 GB` RAM przy 1M z 8-bit KV!, 8-bit `oQ8e` iMatrix + długokontekstowy **`incoai/Qwen4-35B-A3B-DFlash2`**, **`57.2–58.8 GB` RAM** z pełną tablicą N-gram w RAM, `trust_remote_code: true`, `activation_fp16_enabled: true`), **4/4 PASS** w `--stages all` (`401.4s`, szczyt **`156.5 tok/s`** z `incoai` DFlash2),
- **`Swift-Qwen4-35B-A3B-MLX-8bit`** *(NOWOŚĆ — `-56.6%` `<think>`!)* — `ukisai` post-training Qwen 4 35B-A3B VLM (`57.60 GB` RAM, `1M`, `incoai` DFlash2) eliminujący overthinking: w live A/B **`1.85×` szybszy** w kodowaniu (`7.34s` vs `13.59s`, `702` vs `1617` tok. `<think>`) i **`185.0 tok/s`** na JSON-ie faktury (`1.45s`),
- **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** (`mlx-community`, pełny **8-bit `oQ8e` Abliterated VLM**, `58.59 GB` RAM, `1M`, `incoai` DFlash2): TTFT **`0.23s`**, decode **`147.2 tok/s`**,
- **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(NOWY REKORD PRĘDKOŚCI **`178.4 tok/s`**!)* — odcenzurowany Qwen 4 35B-A3B VLM w 4-bit `oQ4e` + **`DFlash2`**, pełne okno **`1M`**, tylko **`34.0 GB` RAM**, **3/3 PASS** w `141.2s` (`bugfix_fs` w **`19.9s`**!), śr. **`105.8 tok/s`** (`128.1` w `refactor_tree`, szczyt **`178.4 tok/s`**!),
- **`Qwen4-35B-A3B-abliterated-MLX-43GB`** (`orcarouter`, mixed **5/6/8-bit** bez warstw 4-bit, `41.7 GB` RAM, `1M`, `DFlash2`): **3/3 PASS** w najszybszym czasie łącznym **`140.1s`** (tylko `11` tur, `refactor_tree` w `43.1s`, `81.9` śr. / `105.6` szczyt),
- **`GLM-OCR-8bit`** (`1.51 GB` RAM, **`221.1 tok/s`**, `128k`), **`Unlimited-OCR-2-8bit`** (`3.72 GB` RAM, **`170.1 tok/s`**, TTFT `0.25s`, `128k`, bounding-boxy `<PAGE><BLOCK>`), **`granite-docling-v2-2b-mlx`** (`2.85 GB` RAM, `49.9 tok/s`), **`offstage-macos-cua-v2-8b-mlx-8bit`** (`9.26 GB` RAM, `qwen3_vl`, `61.6 tok/s`, macOS GUI grounding), **`kev-9b-8bit`** (`8.99 GB` RAM, skalibrowany model decyzyjny/klasyfikator `Qwen3.5-9B`, `256k`, `temperature: 0.0`, TTFT `0.28s`) oraz adapter **`sliderforthewin/Looped-Qwen4-35B-A3B`** (`0.35 GB`, `mlx/default_t3` pod `Splash 1.7.8-m1`),
- **`ERNIE-5.5-Flash-Preview`** (Baidu FP4+FP8 MoE 280B/14B akt., 512 eksp. top-10, 43 warstwy, **`155.4 GB` RAM**, `trust_remote_code: true`, bundled DSpark MTP **`85.1% / 3.08 tok/cykl`**, **`26.7–35.1 tok/s`**, PASS `401.4s` — bug [`#5753`](https://github.com/jundot/omlx/issues/5753) naprawiony oficjalnie w `oMLX 0.8.5rc2`),
- **`Inkling-2-Mini-oQ4e-mtp-SPLASH`** (**Splash `1.7.5-m1`** + `DFlash2`, `23.1 GB` RAM, **3/3 PASS**, śr. **`97.9 tok/s`**, `104.0` w `refactor_tree` i `100.0 tok/s` @70.8k) oraz natywny **`Inkling-2-Mini-oQ4e-mtp`** (`oMLX 0.8.5rc2` + natywny **`DFlash2`** `#5808`, **`16.3 GB` RAM**, **3/3 PASS** w `310.4s`, śr. **`64.5 tok/s`**, DFlash2 **`81.1%` / do `95.4%` (`5.43 tok/cykl`)**),
- **`flint-v1.1-MLX-8bit`** (`39.4 GiB`, 8-bit 40B MoE, `64.9 tok/s` w `repo`) obok sprawdzonego **`flint-oQ8e`** (`63.5–66.4 tok/s`, `2/3 PASS`) oraz **`Ternary-Bonsai-2.5-27B-mlx-2bit`** (`8.26 GB` RAM, 2-bit Hadamard VLM, `30.1 tok/s`),
- **`Inkling-Small-mxfp4`** (Thinking Machines Inkling 1 Small MoE VLM, 130.6 GB, 256 eksp. top-6, **40.2 tok/s**, PASS `124.4s`),
- **`Hy4-flash-oQ4h-mtp`** (Tencent Hy4-flash MoE VLM, 512 eksp. top-16, format `oQh`, 123.4 GB, Lightning MTP **84.9%**, **35.7 tok/s**, PASS `181.7s`, jakość 10/10 po fixach `#5534`/`#5476`),
- **`Qwen3.8-Flash-Next-oQ5e-mtp`** (~119.9 GB, **67.5–97 tok/s**) oraz **`Qwen3.8-Flash-Next-oQ6e-mtp`** (6-bit, ~141.1 GB, **60.6–66.8 tok/s**) i **`Qwen3.8-Flash-Next-MTPLX-Optimized-Speed`** (**~73.5 tok/s**),
- **`GLM-5.3-Flash-oQ4e-mtp`** (320B MoE / 18B akt., `174.7 GB` w 100% w RAM + **`incoai/GLM-5.3-Flash-DFlash2`** 4-bit, akceptacja `86.6–92.9%` / `3.57–4.29 tok/cykl`, TTFT **`0.16–0.22s`**, **`33.1–40.8 tok/s`** — `+18–20%` vs MTP na `oMLX 0.8.8`),
- **`gemma-4-12B-it-oQ8e-mtp`** (Any-to-Any VLM/Audio, 13.0 GB, **51.4–68.4 tok/s**) oraz **`gemma-4-31B-it-oQ6e-mtp`** (Dense 31B VLM, 26.3 GB, `gemma4_verify_kernel`, **32.4–34.0 tok/s**),
- **`Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed`** (2-bit Hadamard 27B VLM, tylko **8.23 GB RAM**, **31.4 tok/s**) oraz **`Nanbeige4.3-33B-MLX-6bit`** (Dense 33B, okno **512k tokenów**, **19.6 tok/s**),
- autonomicznego agenta kodującego **`flint-oQ8e`** (MoE 39.8B, 2.5B akt./tok, do **74.1 tok/s**), **`DeepSeek-V4-Flash-0731-MXFP4-MLX`**, **`Qwen3.8-27B-Coder390-...-MTP-DFlash2`**, **`Qwen3.8-27B-Uncensored-MLX-SPLASH`** (**Splash 1.7.5-m1**, **3/3 PASS**, **80.5 tok/s** śr. / do **118.0 tok/s** na M1/M2) oraz modeli zarchiwizowanych na zewnętrznym dysku USB-C z oznaczeniem **`[HDD]`** (`MiniMax-M3-ConfigI-MLX`, `Qwen3.5-122B`, `Qwen3-Coder-Next`, `Qwen3-235B`, `Step-3.5-Flash`, `Qwen3.8-27B-FP16_huzar_v1` / `-SPLASH`) — znajdziesz w plikach:

👉 **[Case Study: Qwen4 na oMLX — 1M Kontekstu & Offline Plan→Build (Qwen4.md)](Qwen4.md)**  
👉 **[Przewodnik Użytkownika & Use Cases dla 7 Ról (HowTo_JakUzywac.md)](HowTo_JakUzywac.md)**  
👉 **[Konfiguracja Techniczna Modeli & Hugging Face (konfiguracja-modeli.md)](konfiguracja-modeli.md)**

---

## 🚀 Nowości i optymalizacje w oMLX 0.8.6rc1 & Splash 1.7.8-m1

Konfiguracja jest w 100% zgodna z **oMLX `0.8.6rc1`** (build `4147`, schemat `SETTINGS_VERSION = 3`, `89` pól, usunięty przestarzały klucz `qwen4_gdn_decode_wide_proj`, dodane pola `tls.*` i `huggingface.token` w `settings.json`), **Hermes Agent `v1.0.0`** (schemat `v57`, `voice.auto_tts: true`) oraz silnikiem **Splash M1 `1.7.8-m1`** i automatycznie wykorzystuje najnowsze usprawnienia:
- **Natywny `DFlash2` dla `Qwen4-35B-A3B` (`#6059`, `RadixArk/Qwen4-35B-A3B-Dflash2`):** Aktywny dla obu modeli Qwen 4 (`oQ8e-mtp` i `Uncensored-oQ4e-mtp`). Na `oQ8e` podniósł średnią akceptację z `2.51` → **`2.83 tok/cykl`** i skrócił pełny 4-etapowy test `--stages all` do **`401.4s`** (**4/4 PASS**, `bugfix_fs` w **`25.5s`**!), a na 4-bitowym `Qwen4-35B-A3B-Uncensored-oQ4e-mtp` (`34.0 GB` RAM) wykręcił nowy absolutny rekord prędkości maszyny **`178.4 tok/s`** (śr. **`105.8 tok/s`**, **3/3 PASS** w `141.2s`, `bugfix_fs` w **`19.9s`**!).
- **Nowy silnik Splash M1 `1.7.7-m1.1` (`paperniuk/splash`):** Pełne wsparcie `Qwen4-35B-A3B` (`1M` + `DFlash2` + `Looped-Qwen4` `--loop-adapter`), zachowywanie stanu na końcu odpowiedzi (wznawianie kolejnej tury bez powtórnego prefillu odpowiedzi), szybszy decode Qwen4 na M1/M2 (`#125`) oraz poprawki residency heartbeat `#128`.
- **oMLX `0.8.5rc2` (build `4079`, schemat `v3`):** Oficjalny fix naszego zgłoszenia [`jundot/omlx#5753`](https://github.com/jundot/omlx/issues/5753) dla `ERNIE-5.5-Flash-Preview` na M2 Ultra, natywny **`DFlash2` dla `Inkling-2-Mini`** (`#5808` — **3/3 PASS**, **`64.5 tok/s`** śr., akceptacja do `95.4% / 5.43 tok/cykl` w `16.3 GB` RAM), *fused sampler* (`#5845`), 6/8-bit verify QMV na M1/M2 (`#5304`) oraz eksperymentalny silnik HF Transformers (`integrations.transformers_engine_enabled`).
- **Akceleracja `activation_fp16_enabled: true` i `attn_fused` w Qwen3.8-Flash-Next (PR #4901, #4988, #5028):** Na procesorze M2 Ultra przełączenie liści `bfloat16 -> float16` (2 471 tensorów) odblokowuje natywne ścieżki FP16 i naprawia limit wątków grupy (`Thread group size 1024 > 896`) w nowym dwuprzebiegowym kernelu `omlx_qwen4_attn_sdpa2_gate`, podnosząc prędkość generowania `Qwen3.8-Flash-Next-oQ5e-mtp` w fazie czystego rozumowania z 39.6 do **62.56 tok/s** (+58%, TTFT 0.48s) i do **~97 tok/s** na kodzie.
- **Kernele M1/M2 Verify MMA dla warstw 6-bit i 8-bit (PR #4898, #4990, `b5c7793e`):** Wielowierszowe kernele dekodowania i weryfikacji MTP/DFlash2 obsługują teraz warstwy 2-, 3-, 6- i 8-bitowe (w tym 6-row 8-bit batched decode), przyspieszając `flint-oQ8e`, `Qwen3.5-122B-9bit` i `Qwen3.8-Flash-Next-oQ5e-mtp`.
- **Współdzielenie cache'u promptu systemowego na modelach hybrydowych (PR #4994) oraz stabilność banków KV (PR #4916, #4936, #4971):** Zachowanie prompt cache pomiędzy sesjami i turami narzędziowymi Hermesa oraz eliminacja narostu pamięci RAM przez banki KV na długim kontekście.
- **Natywna obsługa Attention Sinks w TurboQuant KV (PR #4856) & Zabezpieczenie `incomplete_tool_call` (PR #4869):** Zespolone kernele przyjmują bufor attention sinks, a pętla agenta Hermes jest chroniona przed uciętymi wywołaniami narzędzi.

---

## ⚡ Warianty Architektury

Repozytorium udostępnia dwa gotowe warianty konfiguracji:

1. **Wariant 1 (Domyślny & Rekomendowany): `Zero-Swap Dynamic` (Kompresor = Model Sesji)**
   - Model główny: `Qwen3.8-Flash-Next-oQ5e-mtp` (domyślny) lub nowy **lider 1M `Qwen4-35B-A3B-oQ8e-mtp`** / odcenzurowane **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** / **`Qwen4-35B-A3B-abliterated-MLX-43GB`** / **`Uncensored-oQ4e-mtp`** oraz dowolny z **40 modeli w Hermesie** (`42` w oMLX, m.in. `Inkling-2-Mini-oQ4e-mtp`, `DeepSeek-V4-Flash-0731-MXFP4-MLX`, `Inkling-Small-mxfp4`, `Hy4-flash-oQ4h-mtp`, `ERNIE-5.5-Flash-Preview`, `flint-oQ8e`, OCR v2 `GLM-OCR-8bit`/`Unlimited-OCR-2-8bit`, `offstage-macos-cua-v2` czy klasyfikator `kev-9b-8bit`)
   - Kompresor: **Dynamiczny** (`auxiliary.compression.provider: auto`, `model: ''`) — zawsze kompresuje ten model, z którym aktualnie prowadzona jest rozmowa.
   - *Brak opóźnień związanych z przełączaniem modeli w pamięci RAM (0s swap latency) dla wszystkich 40 modeli.*

2. **Wariant 2: `Dual-Model Resident` (Dedykowany Szybki Kompresor 27B)**
   - Model główny: `Qwen3.8-Flash-Next-oQ5e-mtp` (256k) lub `Qwen4-35B-A3B-oQ8e-mtp` (1M)
   - Kompresor: `Qwen3.8-27B-Uncensored-MLX-SPLASH` (256k, ~15 GB w RAM, `is_pinned: true`, silnik **Splash 1.8.0-m1.1**)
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

### 🔁 Tryb `Looped-Qwen4` (`T=3` / 72 warstwy) na osobnym porcie `8001` (`Splash 1.8.2-m1.1` + `SplashControl v1.35.0` GUI)

Wszystkie 4 lokalne warianty `Qwen4-35B-A3B` (`official`, `huihui`, `uncensored-4bit`, `43gb`) są gotowe do pracy z adapterem **`sliderforthewin/Looped-Qwen4-35B-A3B`** (`mlx/default_t3` — 3 przejścia środkowych warstw `L12..27` = 72 efektywne warstwy, ~`83–96 tok/s`, **4/4 PASS** w teście A/B vs `3/4` Stock `T=1`, do `-49%` krótszy `<think>`) na osobnym porcie **`8001`** (powyżej portu `8000` serwera oMLX), w 100% offline z drafterem `incoai/Qwen4-35B-A3B-DFlash2`:

```bash
# Uruchomienie wybranego wariantu Looped-Qwen4 na porcie 8001 (domyślnie: uncensored-4bit ~20 GB RAM):
./run-looped-qwen4.sh                   # dsif2012 4-bit Uncensored (~20 GB RAM, 89.7 tok/s) [domyślny]
./run-looped-qwen4.sh official          # Qwen4-35B-A3B-oQ8e-mtp (~35 GB RAM, 91.1 tok/s)
./run-looped-qwen4.sh huihui            # Huihui 8-bit Abliterated (~35 GB RAM, 83-96 tok/s)
./run-looped-qwen4.sh 43gb              # orcarouter 5/6/8-bit text-only (~26 GB RAM, 94.4 tok/s)

# Status i zatrzymanie:
./run-looped-qwen4.sh status
./run-looped-qwen4.sh stop
```

- **GUI `SplashControl` (`/Applications/Splash.app`):** Skonfigurowane na port **`8001`**, silnik `/opt/homebrew/bin/splash-m1` (`1.8.2-m1.1`), `maxContext: 1M`, `kvFormat: int8`, `strictThinking: true`, `loopAdapterEnabled: true` (`qwen4-t3`), `--offline` oraz wszystkie 4 modele zarejestrowane w `~/Library/Application Support/Splash/models/` (`models=4`) — obsługuje bezpośredni start z GUI i podgląd live (`adopted_external`) instancji `./run-looped-qwen4.sh`.
- **Bezpieczny dostęp zdalny (wyłącznie Tailscale, ZERO ekspozycji w LAN):** `Splash` pozostaje zbindowany wyłącznie do `127.0.0.1:8001` (brak nasłuchu w LAN/Wi-Fi), a zdalne urządzenia w sieci Tailscale łączą się z `http://100.123.37.101:8001/v1` przez trwały tunel `tailscale serve --bg --tcp 8001 tcp://127.0.0.1:8001` (wyłączenie: `tailscale serve --tcp=8001 off`) oraz `allowedHost` w `SplashControl` / auto-detekcję `--allowed-host` w `./run-looped-qwen4.sh`.
- **Hermes Agent (`providers.splash`):** Jeden uniwersalny wpis **`default`** („Qwen 4 Looped”, `http://127.0.0.1:8001/v1`, okno `1M`, automatyczna podmiana na IP Tailscale w `./switch-variant.sh --remote`), np. `hermes --provider splash -m default` — zawsze trafia w aktualnie załadowany model w `SplashControl`.
- **OpenCode CLI (`splash_loop/default`) & Cherry Studio (`Splash :8001` → `Qwen 4 Looped`):** Jeden uniwersalny wpis **`default`** (`http://127.0.0.1:8001/v1`) obok pełnej listy modeli **`omlx/*`** (`http://127.0.0.1:8000/v1`).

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

- **[`Qwen4.md`](Qwen4.md)** – Case study **„Qwen4 na oMLX”**: budżet RAM dla lokalnego okna `1M`, wyniki `--stages all` (`4/4 PASS`) oraz pilotaż 100% offline `Plan (oQ6e) → Build (Qwen4)` w OpenCode `v2.4.5` (`16.4s` swap LRU, szczyt **`153.9 tok/s`**).
- **[`HowTo_JakUzywac.md`](HowTo_JakUzywac.md)** – Praktyczny przewodnik jak uruchamiać Hermesa oraz dobór modeli pod kątem 7 ról zawodowych i użytkowych.
- **[`konfiguracja-modeli.md`](konfiguracja-modeli.md)** – Kompletna dokumentacja techniczna **35 modeli w Hermesie (37 w oMLX)**, linki Hugging Face oraz wyniki wieloetapowych benchmarków (w tym rodzina Qwen 4 1M z `DFlash2`).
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
