# Qwen4 na oMLX — Case Study (Lokalny Kontekst 1M & Workflow Plan → Build 100% Offline)

**Data pomiarów:** 4–31 grudnia 2026  
**Platforma:** Mac Studio M2 Ultra (192 GB Unified Memory, sufit Metal `iogpu.wired_limit_mb=186777` / `186 GB`)  
**Aktualny stos (31.12.2026):** `oMLX 0.8.10.dev2` (build `4731`, `cache_compression: true`), `Splash M1 1.9.3-m1`, `SplashControl v1.42.0`, `llama-swap v287` (`*:8002` → `:8001`), `OpenCode v2.6.7`, `Hermes Agent v1.1.2`  
**Lider codzienny (Splash `1.9.3-m1` + PEFT LoRA):** [`mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`](https://huggingface.co/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp) (`qwen4-huihui-opencode` / `qwen4-huihui-hermes`)  
**Model bazowy (oMLX Executor 1M):** [`mlx-community/Qwen4-35B-A3B-oQ8e-mtp`](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ8e-mtp)  
**Model planujący (Planner 6-bit + DFlash2):** [`Jundot/Qwen3.8-Flash-Next-oQ6e-mtp`](https://huggingface.co/Jundot/Qwen3.8-Flash-Next-oQ6e-mtp)

---

## 1. Streszczenie (TL;DR)

Wdrożenie **`Qwen4-35B-A3B-oQ8e-mtp`** na stabilnym **`oMLX 0.8.5`** ustanowiło nowy rekord jakości i wydajności na Mac Studio M2 Ultra oraz umożliwiło uruchomienie **w pełni lokalnego, działającego w 100% offline dwuetapowego workflow `Plan → Build`** w OpenCode `v2.4.5`:

- **Pełny 4-etapowy benchmark (`omlx_bench.sh --stages all`):** **4/4 PASS** w `406.1s` *(pierwszy lokalny model przechodzący wszystkie 4 etapy, w tym trudny SAT-solver `bugfix_dpll` przy `47.1k` promptu)* — średnio **`103.4 tok/s`**, szczyt **`147.8 tok/s`** (Lightning MTP `75.4%`, do `5.57 tok/cykl`).
- **Lokalne okno kontekstu `1 048 576` (1M) w `~70 GB` RAM:** dzięki hybrydowej architekturze (**tylko 10 z 40 warstw** używa pełnej uwagi `KVCache`) oraz kompresji **8-bit TurboQuant KV**, pełny 1 milion tokenów zajmuje zaledwie `~10–12 GiB` KV cache obok `57.94 GB` wag 8-bit `oQ8e` (z pełną tablicą N-gram 23 GB w RAM, bez offloadu na SSD). Pod limitem `186 GB` zostaje **>105 GB zapasu**.
- **Pilotaż E2E 100% offline (`Plan` na `oQ6e` → `Build` na `Qwen4`):**
  - Faza 1 (`--agent plan` → `Qwen3.8-Flash-Next-oQ6e-mtp`): `193.6s` *(z ładowaniem 141 GB z SSD)*, `60.3–100.3 tok/s`, plik źródłowy nietknięty (`read-only`), konkretny plan (`10 835` znaków).
  - Automatyczny swap LRU w `oMLX 0.8.5` (`oQ6e` 141 GB → `Qwen4` 58 GB): **`16.4s`** (`1.8s` wyładowanie + `14.6s` ładowanie), **`0` błędów `HTTP 507`**, **`0` ukrytych swapów** ze strony agentów `title`/`explore`.
  - Faza 2 (`--agent build` → `Qwen4-35B-A3B-oQ8e-mtp`): `193.2s` *(w tym swap)*, `15` tur (`18 644` tokenów), **`97.5–153.9 tok/s`** *(nowy rekord szczytowy **`153.9 tok/s`**, ważona śr. czystego decode **`115.9 tok/s`**, TTFT `0.47–1.29s`)*, **100% ukrytych testów jednostkowych PASS (`rc=0`)**.

---

## 2. Architektura `Qwen4-35B-A3B-oQ8e-mtp` i Matematyka Pamięci dla 1M Kontekstu

`oMLX 0.8.5` (build `4100`) wprowadził day-0 wsparcie architektury `qwen4_moe` (`#5921`) ze wspólnym potokiem `activation_fp16_enabled: true` i `Lightning MTP`. Telemetria `omlx.memory_monitor` z `server.log` potwierdza wyjątkową efektywność pamięciową tego modelu:

```text
Model info set: 40 layers (10 KVCache), 2 KV heads, 16 Q heads, 256 head_dim.
Estimated memory per 64-token block: 1.42 MB, KV override 22.73 KB/tok
```

| Składnik pamięci w RAM (`186 GB` sufit Metal) | Alokacja | Szczegóły techniczne |
| :--- | ---: | :--- |
| **Wagi modelu 8-bit `oQ8e` iMatrix + MTP + VLM** | `~35 GB` | 35B MoE (256 ekspertów, top-8 = `3B` akt./tok), natywne VLM (obraz/wideo) |
| **Tablica N-gram PLE w RAM** (`qwen4_ple_ssd_offload: false`) | `~23 GB` | 100% rezydentna w Unified Memory — zero opóźnień I/O z SSD |
| **Razem model załadowany w oMLX** | **`57.94 GB`** | Rozmiar na SSD: `62.1 GB` (`28` plików) |
| **KV Cache przy pełnym `1 048 576` (1M) z 8-bit TurboQuant KV** | **`~10–12 GiB`** | Tylko **10/40 warstw** używa KVCache (`30` warstw liniowych/GDN o stałym stanie; surowe FP16 = `20.0 GiB` @1M) |
| **Łącznie przy pełnym 1M kontekstu** | **`~70 GB`** | **Ponad `105 GB` bezpiecznego zapasu** pod limitem `186 GB`! |

Kluczowe ustawienia aktywne 1:1 w oMLX (`model_settings*.json`), Hermesie (`config*.yaml`) oraz OpenCode (`opencode.json*`):
- `max_context_window: 1048576` (`1M`), `max_tokens: 32768`,
- `trust_remote_code: true`, `mtp_enabled: true`, `activation_fp16_enabled: true`,
- `qwen4_ple_ssd_offload: false`, `turboquant_kv_enabled: true`, `turboquant_kv_bits: 8.0`.

---

## 3. Benchmark Wieloetapowy (`omlx_bench.sh --stages all`)

Pełny 4-etapowy przebieg (`bench_results/20261204_233027`, `--variant high`, `--timeout 300`) — jedyny przetestowany model, który przeszedł wszystkie cztery etapy łącznie z trudnym SAT-solverem DPLL (`CanItEdit 85_dpll`):

| Etap (`--stages all`) | Wynik | Czas | Tury | Max prompt | Śr. `tok/s` | Szczyt `tok/s` | Lightning MTP (`tok/cykl`) |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `repo` *(opis repo + cold load 58 GB)* | **PASS** | `48.5s` | `3` | `27 782` | `76.4` | — | `70.0%` (`2.20`) |
| `refactor_tree` *(`CanItEdit 24_tree_abstractions`)* | **PASS** | `36.7s` | `6` | `23 888` | **`125.0`** | **`147.8`** | `76.5%` (`2.88`) |
| `bugfix_fs` *(`CanItEdit 104_filesystem`)* | **PASS** | `53.2s` | `4` | `24 070` | **`97.3`** | — | `73.8%` (`2.27`) |
| `bugfix_dpll` *(`CanItEdit 85_dpll` — SAT-solver)* | **PASS** | `262.1s` | `9` | **`47 067`** | **`100.8`** | **`130.4`** *@43.2k* | `76.8%` (`2.50`, szczyt **`5.57`**) |
| **Podsumowanie (`4/4 PASS`)** | **4/4 PASS** | **`406.1s`** | `22` | `47 067` | **`103.4`** | **`147.8`** | **`75.4%` (`2.51`)** |

Nawet przy `47.1k` tokenów promptu w końcowych turach `bugfix_dpll` model utrzymywał **`89.2–98.8 tok/s`** przy `TTFT 0.56–1.17s`.

---

## 4. Architektura 100% Offline w OpenCode `v2.4.5`: `Plan (oQ6e)` → `Build (Qwen4 1M)`

### Motywacja
`Qwen4-35B-A3B-oQ8e-mtp` aktywuje tylko `3B` parametrów na token: w wykonaniu konkretnego planu jest błyskawiczny i bezbłędny, natomiast do najgłębszej analizy architektonicznej warto zaprzęc cięższy model 6-bitowy **`Qwen3.8-Flash-Next-oQ6e-mtp`** (`141.1 GB` RAM, `60–100 tok/s`). Oba modele nie zmieszczą się jednocześnie w `186 GB` (`141.1 + 57.9 = 199.0 GB`), ale przy czystym rozdzieleniu faz `oMLX 0.8.5` (`engine_pool.py`) wykonuje **pojedynczy automatyczny swap LRU** bez żadnych błędów pamięci.

```mermaid
flowchart TD
    Start["Użytkownik w OpenCode v2.4.5"] --> Default["Domyślny agent: build<br/>omlx/Qwen4-35B-A3B-oQ8e-mtp<br/>(57.9 GB RAM, 1M kontekst, 103-154 tok/s)"]
    Default -->|"Klawisz Tab na trudne zadanie<br/>(swap LRU: 33.8s)"| Plan["Agent: plan (read-only)<br/>omlx/Qwen3.8-Flash-Next-oQ6e-mtp<br/>(141.1 GB RAM, 6-bit, 256k, 60-100 tok/s)"]
    Plan -->|"subagent explore dziedziczy oQ6e (0 swapów)"| Blueprint["Konkretny Plan Zmian<br/>(pliki, sygnatury, niezmienniki, Non-Goals, testy)"]
    Blueprint -->|"Klawisz Tab → build<br/>(1× swap LRU: 16.4s, 0 HTTP 507)"| Build["Agent: build (read/write/bash)<br/>omlx/Qwen4-35B-A3B-oQ8e-mtp<br/>(0 dalszych swapów, 100% offline)"]
    Build --> Tests["Edycje + Testy Jednostkowe PASS"]
```

### Konfiguracja (`opencode.json` / `opencode.json.remote`, schemat v2 `"agents"`)

OpenCode `v2.4.5` wprowadził natywny, nieprzestarzały klucz **`"agents"`** (`Config.AgentEncoded`, `0` ostrzeżeń normalizacji; stary `"agent"` jest `@deprecated`). Konfiguracja zachowuje wbudowane uprawnienia read-only agenta `plan` (w tym zapis planów w `~/.opencode/plan/*`) i nie nadpisuje `explore`/`general`, dzięki czemu subagenty dziedziczą model aktywnego agenta:

```json
  "model": "omlx/Qwen4-35B-A3B-oQ8e-mtp",
  "agents": {
    "plan": {
      "model": "omlx/Qwen3.8-Flash-Next-oQ6e-mtp",
      "system": "You are the architectural planner preparing an unambiguous execution blueprint for a fast local executor model (Qwen4-35B-A3B, 1M context). Always inspect the actual repository files before proposing changes. Your final plan MUST be concrete and self-contained, specifying: (1) exact file paths ([MODIFY]/[NEW]/[DELETE]) and target symbols/functions, (2) data structures, signatures, invariants, and edge cases, (3) explicit Non-Goals (what must NOT be changed), (4) ordered atomic implementation steps, and (5) exact test/build commands and pass criteria."
    },
    "build": {
      "model": "omlx/Qwen4-35B-A3B-oQ8e-mtp"
    }
  }
```
*(W `opencode.json.remote` identyczny blok korzysta z prefiksu `omlxremote/` przez Tailscale VPN.)*

Walidacja schematu (`opencode reload` → `opencode debug config --print-logs` → `opencode debug agents`):
- **`0` ostrzeżeń normalizacji / deprecacji**,
- `plan` → `model: {'id': 'Qwen3.8-Flash-Next-oQ6e-mtp', 'providerID': 'omlx'}`, `system_len: 556`, `perms: 9`, `instructions: True`,
- `build` → `model: {'id': 'Qwen4-35B-A3B-oQ8e-mtp', 'providerID': 'omlx'}`, `perms: 7`,
- `explore`, `general`, `title`, `summary`, `compaction` → `model: None` (dziedziczenie).

---

## 5. Wyniki Testu Pilotażowego E2E (100% Offline, `CanItEdit / refactor_tree`)

Przeprowadzono pełny, izolowany test end-to-end na zadaniu `24_tree_abstractions` (`refactor_tree.json` — refaktoring struktur drzewiastych na niemutowalne i łańcuchowe, weryfikowany ukrytym zestawem testów jednostkowych). Żadne z wywołań `opencode run` **nie otrzymało flagi `--model`** — wybór modeli i swap były w 100% sterowane przez nową konfigurację.

### Tabela Zbiorcza Pilotażu

| Etap | Model wybrany automatycznie | Czas | Tury / Tokeny | Prędkość decode (`tok/s`) | Obserwacja z `~/.omlx/logs/server.log` |
| :--- | :--- | ---: | :---: | :---: | :--- |
| **Faza 1 (`--agent plan`)** | `Qwen3.8-Flash-Next-oQ6e-mtp` | `193.6s` *(w tym `34.1s` cold load)* | `5` tur / `8 900` tok. (`10 835` zn. planu) | `60.3 – 100.3 tok/s` (TTFT `0.70–1.53s`) | `solution.py` **nietknięty**; wyłącznie `oQ6e` |
| **Automatyczny Swap LRU (`oQ6e → Qwen4`)** | `oMLX 0.8.5` `engine_pool` | **`16.4s`** (`1.8s` unload + `14.6s` load) | — | — | `Evicting 'Qwen3.8-Flash-Next-oQ6e-mtp' to fit 'Qwen4-35B-A3B-oQ8e-mtp' under the admission soft target (208.63GB > 171.00GB)` — **`0` błędów `HTTP 507`** |
| **Faza 2 (`--agent build`)** | `Qwen4-35B-A3B-oQ8e-mtp` | `193.2s` *(w tym `16.4s` swap)* | `15` tur / `18 644` tok. (prompt `12.5k → 32.0k`) | **`97.5 – 153.9 tok/s`** *(ważona śr. czystego decode **`115.9 tok/s`**, TTFT `0.47–1.29s`)* | Nowy rekord szczytowy **`153.9 tok/s`**; wyłącznie `Qwen4` |
| **Ukryte testy jednostkowe** | `python3 test_hidden.py` | — | — | — | **`rc=0` (100% PASS)** |
| **Test powrotny bez `--title` (`Qwen4 → oQ6e`)** | `Qwen3.8-Flash-Next-oQ6e-mtp` | **`33.8s`** swap (`1.1s` unload + `32.7s` load) | `1` tura | `31.6 tok/s` (`16` tok.) | Potwierdzono **`0` ukrytych swapów** ze strony agenta `title` |

### Wybrane Tury Egzekucji `Qwen4-35B-A3B-oQ8e-mtp` (Faza 2)

| Tura | Prompt (tok.) | Wygenerowane tokeny | TTFT | Czas całkowity | Prędkość decode |
| :---: | ---: | ---: | ---: | ---: | ---: |
| 1 | `12 518` | `91` | `2.77s` | `3.44s` | **`135.0 tok/s`** |
| 2 | `13 312` | `835` | `0.76s` | `6.19s` | **`153.9 tok/s`** *(szczyt!)* |
| 3 | `14 192` | `1 324` | `0.75s` | `10.94s` | **`130.0 tok/s`** |
| 9 | `19 458` | `5 322` | `1.03s` | `46.29s` | **`117.6 tok/s`** |
| 11 | `25 452` | `192` | `0.73s` | `2.19s` | **`131.0 tok/s`** |
| 12 | `25 675` | `4 596` | `0.47s` | `41.46s` | **`112.1 tok/s`** |
| 15 | `31 959` | `1 269` | `0.74s` | `13.76s` | **`97.5 tok/s`** |

---

## 6. Praktyczny Workflow i Wnioski Architektoniczne

### Jak używać na co dzień
1. **OpenCode (`opencode`):**
   - Startujesz od razu w domyślnym agencie **`build`** na **`Qwen4-35B-A3B-oQ8e-mtp`** (`1M` kontekstu, `103–154 tok/s`) — do codziennych zadań nie płacisz ani sekundy narzutu.
   - Przy większym refaktoringu lub analizie architektury naciskasz **`Tab`** → przełączasz się na **`plan`** (`Qwen3.8-Flash-Next-oQ6e-mtp`, read-only, automatyczny swap `33.8s`) i uzgadniasz kompletny plan zmian.
   - Ponownie naciskasz **`Tab`** → wracasz na **`build`** (`Qwen4`, automatyczny swap **`16.4s`**) i wykonujesz cały plan oraz testy z maksymalną szybkością lokalnie.
2. **Hermes Agent (`hermes`):**
   - Bezpośredni start z liderem 1M kontekstu: `hermes -m Qwen4-35B-A3B-oQ8e-mtp`.

### Kluczowe lekcje wdrożeniowe
- **Obie flagi `is_pinned: false` są warunkiem bezbłędnego swapu LRU:** gdyby którykolwiek z pary `oQ6e` / `Qwen4` był przypięty w oMLX, próba załadowania drugiego przekroczyłaby limit `186 GB` (`HTTP 507`).
- **Nie przypisuj osobnego modelu do `explore`/`general` w trybie 100% lokalnym:** pozostawienie `model: None` zapewnia dziedziczenie modelu aktywnego agenta i eliminuje „ping-pong” pamięciowy w środku fazy.
- **Kontrakt planu ma kluczowe znaczenie dla 3B aktywnych parametrów:** zwięzły inline `"system"` w `agents.plan` (ścieżki, sygnatury, niezmienniki, *Non-Goals*, komendy testów) gwarantuje, że `Qwen4-35B-A3B` dowozi 100% testów w pierwszym przebiegu.

---

## 7. Aktualizacja `oMLX 0.8.6rc1` + `DFlash2` (`RadixArk/Qwen4-35B-A3B-Dflash2`) & `Qwen4-Uncensored-oQ4e-mtp` (7 Grudnia 2026)

Po aktualizacji do **`oMLX 0.8.6rc1`** (build `4147`, `#6059`) i **`Splash 1.7.7-m1.1`** pobrano oficjalny drafter **`RadixArk/Qwen4-35B-A3B-Dflash2`** (`0.79 GB`, `block=4`, `layers=[19, 23, 27, 31, 35]`) oraz przetestowano go na obu modelach Qwen 4:

| Model (`oMLX 0.8.6rc1` + `DFlash2`) | RAM | Wynik | Czas łączny | `repo` | `refactor_tree` | `bugfix_fs` | `bugfix_dpll` | Śr. / Szczyt `tok/s` | `tok/cykl` |
| :--- | ---: | :---: | ---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`Qwen4-35B-A3B-oQ8e-mtp`** (`DFlash2`) | `57.2 GB` | **4/4 PASS** | **`401.4s`** | **PASS** `35.9s`<br>`77.9 tok/s` | **PASS** `41.8s`<br>`116.1 tok/s` | **PASS** **`25.5s`**<br>`102.3 tok/s` | **PASS** `292.1s`<br>`91.5 tok/s` @44.3k | `99.0` / **`138.7`** | **`2.83`** *(vs `2.51` MTP)* |
| **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** (`dsif2012`, `DFlash2`, VLM) | `34.0 GB` | **3/3 PASS** | `141.2s` | **PASS** `57.8s`<br>`76.4 tok/s` | **PASS** `49.9s`<br>**`128.1 tok/s`** | **PASS** **`19.9s`**<br>`101.6 tok/s` | — | **`105.8`** / **`178.4`** | **`2.88`** *(`3.60` w `refactor_tree`)* |
| **`Qwen4-35B-A3B-abliterated-MLX-43GB`** (`orcarouter`, 5/6/8-bit, `DFlash2`) | `41.7 GB` | **3/3 PASS** | **`140.1s`** | **PASS** `58.4s`<br>`68.4 tok/s` | **PASS** **`43.1s`**<br>`91.0 tok/s` *(4 tury)* | **PASS** `25.0s`<br>`83.0 tok/s` | — | `81.9` / **`105.6`** | `2.37` |
| **`Qwen4-35B-A3B-abliterated-MLX-34GB`** (`orcarouter`, 4/5/8-bit, `DFlash2`) | **`33.1 GB`** | **3/3 PASS** | `145.3s` | **PASS** `58.0s`<br>`67.4 tok/s` | **PASS** `60.4s`<br>**`105.8 tok/s`** | **PASS** `21.8s`<br>`91.8 tok/s` | — | **`89.3`** / **`135.2`** | `2.73` *(`3.31` w `refactor_tree`)* |

- **Wniosek dla rodziny 4 modeli Qwen 4 na M2 Ultra (`oMLX 0.8.6rc1` + `DFlash2`):**
  - **`oQ8e-mtp` (`57.2 GB` RAM, VLM):** numer 1 jakościowo i pod `bugfix_dpll` (**4/4 PASS** w `401.4s`, `2.83 tok/cykl`, `bugfix_fs` `25.5s`).
  - **`orcarouter 43GB` (`41.7 GB` RAM, mixed 5/6/8-bit, text):** najprecyzyjniejszy i najbardziej zwięzły z modeli bez cenzury (`3/3 PASS` w najszybszym czasie łącznym **`140.1s`**, tylko **`11` tur** łącznie, `refactor_tree` w `43.1s` / 4 tury).
  - **`dsif2012 Uncensored-oQ4e-mtp` (`34.0 GB` RAM, 4-bit, VLM):** absolutny rekord prędkości maszyny (**`178.4 tok/s`** szczyt, `105.8` śr., `bugfix_fs` **`19.9s`**) z zachowaną wizją VLM.
  - **`orcarouter 34GB` (`33.1 GB` RAM, mixed 4/5/6/8-bit, text):** `3/3 PASS` (`145.3s`, `89.3` śr. / `135.2 tok/s` szczyt) — **usunięty 8.12.2026** po teście porównawczym (`+33.8 GB` odzyskane na SSD), ponieważ w tym samym budżecie pamięci jest zdominowany przez szybszy VLM `Uncensored-oQ4e-mtp` (`178.4 tok/s`) oraz precyzyjniejszy `orcarouter 43GB` (`140.1s`, `11` tur).
- Dodatkowo pobrano adapter **`sliderforthewin/Looped-Qwen4-35B-A3B`** (`0.35 GB`, `mlx/default_t3` pod `Splash --loop-adapter`) oraz przełączono drafter DFlash2 całej rodziny Qwen 4 na długokontekstowy **`incoai/Qwen4-35B-A3B-DFlash2`** (`754 MB`).

---

## 8. Pełny Przegląd 4 Modeli w Splashu (`:8001`) oraz 5 Wariantów `Qwen4-35B-A3B` (27 Grudnia 2026)

Na Mac Studio M2 Ultra działają równolegle dwa serwery lokalne: **oMLX (`:8000`, `0.8.10.dev2`)** z pełnym zestawem **5 wariantów `Qwen4-35B-A3B`** oraz **Splash M1 (`:8001`, `1.9.3-m1` + `SplashControl v1.42.0`)** zarządzany dynamicznie przez **`llama-swap v287` (`*:8002`)**, z adapterem pętli **`qwen4-t3`** (`72` efektywne warstwy) i adapterami **LoRA** (`~/lora/qwen4-hermes` oraz `~/lora/qwen4-opencode`, `r=32`, `alpha=64`):

| Model (`Qwen4-35B-A3B`, okno `1M`, `1` warstwa MTP) | W Splashu `:8001` | Kwantyzacja (`config.json`) | Dysk | RAM (Splash / oMLX) | Wizja (VLM) | Cenzura | Najważniejsze cechy |
| :--- | :---: | :--- | ---: | :---: | :---: | :---: | :--- |
| **`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(aktywny w Splashu)* | **Tak** *(domyślny)* | **4-bit `oQ4e`** (`base=4-bit`, `gs=64`, `624× 8-bit`, `128× 4-bit`, `1× 6-bit`) | `32.8 GiB` | `~20 GB` / `34.0 GB` | **Tak** | Uncensored | Najlżejszy i najszybszy wariant z wizją (`178.4 tok/s` szczyt w oMLX; `89.7–150.5 tok/s` w Splash `T=3` z `qwen4-hermes` LoRA). |
| **`mlx-community/Qwen4-35B-A3B-oQ8e-mtp`** | **Tak** | **Pełny 8-bit `oQ8e`** (`base=8-bit`, `gs=64`, `389` nadpisań 8-bit) | `57.8 GiB` | `~35 GB` / `58.8 GB` | **Tak** | Oficjalny | **Czyste wagi Alibaby** (zero ingerencji abliteracji) — referencyjna jakość logiczna i kodowa (**4/4 PASS**, `156.5 tok/s` z `incoai` DFlash2). |
| **`mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | **Tak** | **Pełny 8-bit `oQ8e`** (`base=8-bit`, `gs=64`, **te same `389` nadpisań 8-bit**) | `57.8 GiB` | `~35 GB` / `58.6 GB` | **Tak** | Abliterated (uncensored) | **Technicznie bliźniaczy do oficjalnego `oQ8e`** (ten sam rozmiar, kwantyzacja, MTP i VLM), jedyna różnica to usunięty wektor odmów przez Huihui-AI (**4/4 PASS** w Splash `T=3`, `83–101 tok/s`; `147.2 tok/s` w oMLX). |
| **`orcarouter/Qwen4-35B-A3B-abliterated-MLX`** *(`43GB`)* | **Tak** | **Mieszany 4/5/6/8-bit** *(NIE pełny Q8: `base=4-bit`, `484× 8-bit`, `122× 6-bit`, `16× 5-bit`)* | `40.1 GiB` | `~26 GB` / `41.7 GB` | **Nie** (`--language-only`) | Abliterated (uncensored) | **O `~18 GiB` lżejszy niż pełne Q8**, **wyłącznie tekstowy** (brak enkodera obrazu/PDF); najbardziej zwięzły w testach (`3/3 PASS` w `140.1s`, tylko `11` tur; `94.4 tok/s` w Splash `T=3`). |
| **`ukisai/Swift-Qwen4-35B-A3B-MLX-8bit`** | Nie *(tylko oMLX `:8000`)* | **Pełny 8-bit** (`base=8-bit`, `gs=64`, `208` nadpisań 8-bit) | `57.4 GiB` | — / `57.6 GB` | **Tak** | Oficjalny | Post-training pod skrócone rozumowanie (**`-25%` do `-57%` tokenów `<think>`**): **`1.85×` szybszy** w kodowaniu (`7.34s` vs `13.59s`) i **`185.0 tok/s`** na JSON-ie faktury (`1.45s`). |

### Czym w skrócie różnią się większe warianty w Splashu (poza `uncensored`)?
1. **`Qwen4-35B-A3B-oQ8e-mtp` vs `Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`:** Oba są jedynymi **pełnymi 8-bitowymi** modelami w Splashu i pod względem kwantyzacji, rozmiaru (`57.8 GiB`), MTP i wizji VLM są identyczne — różni je wyłącznie abliteracja wag w Huihui (oficjalny `oQ8e` zachowuje 100% nienaruszonych wag Alibaby, a `Huihui` usuwa odmowy).
2. **`orcarouter/Qwen4-35B-A3B-abliterated-MLX` (`43GB`):** Nie jest pełnym Q8 — to **mieszana kwantyzacja 4/5/6/8-bit** (`40.1 GiB` na dysku) i **nie posiada modułu wizji (`vision=False`)**, więc służy wyłącznie do tekstu/kodu (`--language-only`).
3. **Konfiguracja aktywna w `llama-swap v287` (`:8002`) & `SplashControl v1.42.0` (`:8001`):** `maxMemory: 128G`, `maxCacheDisk: 64G`, `--persistent-cache`, `--idle-release 15m`, `--strict-thinking`, `--default-reasoning-effort max` (dla Qwen4), `--offline`, `autoRecover: false` w GUI (automatyczna adopcja aktywnego `splash-m1 :8001`) oraz dostęp zdalny przez Tailscale `100.123.37.101:8002`.
4. **Inne modele z silnikiem Splash pod oMLX (`:8000`):** Niezależnie od `SplashControl`, w `~/.omlx/model_settings.json` działają 3 profile `external_engine: "splash"`: `Inkling-2-Mini-oQ4e-mtp-SPLASH`, `Qwen3.8-27B-Uncensored-MLX-SPLASH` oraz `[HDD] Qwen3.8-27B-FP16_huzar_v1-SPLASH`.

---

## 9. Ewolucja na `Splash M1 1.9.3-m1` + `llama-swap v287` + PEFT LoRA (`harness-hub`) & Benchmark 4 Modeli (27–31 Grudnia 2026)

Między 27 a 31 grudnia 2026 cała rodzina Qwen4 (oraz modele towarzyszące) przeszła na dynamiczny routing **`llama-swap v287` (`*:8002` → `splash-m1 1.9.3-m1 :8001`)** z automatyczną adopcją przez **`SplashControl v1.42.0`** (`autoRecover: false`) i kompletem **6 adapterów PEFT LoRA z `harness-hub`** w `~/lora/` (`qwen4-{hermes,opencode}`, `qwen38-27b-{hermes,opencode}`, `inkling2-{hermes,opencode}`).

### Wyniki bezpośredniego testu jakościowego 4 modeli (30–31.12.2026, `temp=0.0`, 5 zadań: 3× `CanItEdit` + PL logika/VAT + audyt faktury VAT → surowy JSON)

| Model | Silnik / Konfiguracja | `refactor_tree` | `bugfix_fs` | `bugfix_dpll` (28 asercji) | `pl_logic_trap` | `pl_invoice_json` | Wynik / Czas |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| 🥇 **`qwen4-huihui-opencode`** | `Splash 1.9.3-m1` + LoRA + DFlash2 (`58 GB`) | **PASS** `3,8 s` (`275,1 tok/s`) | **PASS** `3,4 s` (`268,1 tok/s`) | **PASS** `45,7 s` (`147,0 tok/s`) | **PASS** `3,8 s` (`150,3 tok/s`) | **PASS** `7,0 s` (`194,5 tok/s`) | **5/5 · `63,7 s`** |
| 🥈 **`nemochonk-nano-95b`** | `Splash 1.9.3-m1` · `splash_128g_med` (`medium`, `55 GB`) | **PASS** `12,8 s` (`117,0 tok/s`) | **PASS** `10,8 s` (`137,4 tok/s`) | FAIL (`length`, `102,4 s`) | **PASS** `5,4 s` (`120,3 tok/s`) | **PASS** `23,7 s` (`113,4 tok/s`) | **4/5 · `155,1 s`** |
| 🥉 **`Qwen3.8-Flash-Next-oQ6e-mtp`** | `oMLX 0.8.10.dev2` + `incoai` DFlash2 (`140 GB`) | **PASS** `84,0 s` (`72,5 tok/s`) | **PASS** `20,1 s` (`85,9 tok/s`) | FAIL (`length`, `123,3 s`) | **PASS** `6,7 s` (`88,1 tok/s`) | FAIL (`length`, `53,2 s`) | **3/5 · `287,3 s`** |
| 4 **`Qwen3.8-Flash-Next-oQ5e-mtp`** | `oMLX 0.8.10.dev2` + `incoai` DFlash2 (`119 GB`) | **PASS** `50,2 s` (`60,6 tok/s`) | **PASS** `58,0 s` (`70,1 tok/s`) | FAIL (`length`, `135,5 s`) | **PASS** `9,2 s` (`72,6 tok/s`) | FAIL (`length`, `61,4 s`) | **3/5 · `314,3 s`** |

- **`qwen4-huihui-opencode` / `qwen4-huihui-hermes`** deklasuje większe modele zarówno jakością (**5/5**), jak i dyscypliną `<think>` oraz prędkością (`147–275 tok/s`, **74–75% akceptacji DFlash2** na edycjach kodu), zasilając obecnie **4 z 6 profili Hermesa** (`Developer`, `research`, `ops`, `assistant`) bez jakichkolwiek swapów pamięci.
- W `oMLX 0.8.10.dev2` naprawiono ponadto zawieszanie GPU Qwen4 na M2 przed macOS 27 (`#7319`, `#7321`).
