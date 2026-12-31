# oMLX, Splash & Hermes Setup (Mac Studio M2 Ultra · 192 GB)

Zestaw zwersjonowanych i przetestowanych w boju konfiguracji lokalnej inferencji AI na Apple Silicon (Mac Studio M2 Ultra, **192 GB Unified Memory**, sufit Metal **`186 GB`**) obejmujący cały ekosystem:
- **oMLX `0.8.10.dev2`** (build `4731`, port `:8000`, `cache.cache_compression: true`, 32 modele w `model_settings.json`),
- **Splash M1 `1.9.3-m1`** (`paperniuk/splash`, port `:8001`) + **`SplashControl v1.42.0`** (`autoRecover: false`, telemetria live),
- **`llama-swap v287`** (`*:8002` → `:8001`, **21 profili Splash** z 6 adapterami PEFT LoRA z `harness-hub` i automatyczną adopcją przez SplashControl GUI),
- **Hermes Agent `v1.1.2`** (schemat `v61`, **6 wyspecjalizowanych profili agentów**, lokalne STT `large-v3-turbo` PL, **30 modeli `omlx` + 13 `splash` + 1 `splash_gui`**),
- **OpenCode CLI `v2.6.7`** (**32 modele `omlx` + 13 `splash` z `*-opencode` LoRA + 1 `splash_loop`**), z automatycznym trybem zdalnym `--remote` dla laptopa przez **Tailscale VPN**.

---

## 🏆 Aktualny Lider & Benchmark Jakościowy (30–31 Grudnia 2026)

Na Mac Studio M2 Ultra (192 GB) codziennym numerem 1 został **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** uruchamiany na silniku **`Splash M1 1.9.3-m1`** przez **`llama-swap :8002`** z dedykowanymi adapterami PEFT LoRA (`qwen4-opencode` / `qwen4-hermes`) oraz drafterem `incoai/Qwen4-35B-A3B-DFlash2`.

### Porównanie 1:1 na identycznym pakiecie 5 zadań (`temp=0.0`: 3× `CanItEdit` z ukrytymi testami + polska logika/VAT + audyt faktury VAT → surowy JSON)

| # | Model (Silnik / Kwant / RAM) | Wynik | Łączny czas | Prędkość (`tok/s`) | Uwagi jakościowe i praktyczna rola |
| :-: | :--- | :---: | ---: | :---: | :--- |
| 🥇 | **`qwen4-huihui-opencode`**<br>*(Splash `1.9.3-m1` · 8-bit + LoRA + DFlash2 · `~58 GB`)* | **5 / 5 (100%)** | **`63,7 s`** | **`147 – 275 tok/s`** | Jedyny model zdający wszystkie 5 zadań włącznie z `bugfix_dpll` (28 asercji) i czystym JSON-em faktury; zdyscyplinowane `<think>`, **74–75% akceptacji DFlash2**. Zasila 4 profile Hermesa w trybie zero-swap (`qwen4-huihui-hermes`). |
| 🥈 | **`nemochonk-nano-95b`** *(Mistral 5 Nano)*<br>*(Splash `1.9.3-m1` · `splash_128g_med`: `medium` + `4096` budget · `~55 GB`)* | **4 / 5 (80%)** | `155,1 s` | **`81 – 137 tok/s`** | Z `medium` + budżetem `4096` tokenów myślenia daje wzorową polszczyznę, czysty JSON faktury i świetny VLM `1M` (`95,3 tok/s` śr. w benchmarku); jedyny FAIL na `bugfix_dpll`. Zasila profil **`office-pl` (`Office.pl`)**. |
| 🥉 | **`Qwen3.8-Flash-Next-oQ6e-mtp`**<br>*(oMLX `0.8.10.dev2` + `incoai/Qwen3.8-Flash-Next-DFlash2` · `140 GB`)* | `3 / 5 (60%)` | `287,3 s` | **`67,2 – 88,1 tok/s`** | Wyraźnie szybszy od `oQ5e` (`+10%` do `+22,5%`, `3,84 tok/cykl`) dzięki 6-bitowym kernelom MLX i wyższej akceptacji DFlash2; w `bugfix_dpll` i fakturze wpadał w `length` bez budżetu `<think>`. Agent `plan` w OpenCode. |
| 4 | **`Qwen3.8-Flash-Next-oQ5e-mtp`**<br>*(oMLX `0.8.10.dev2` + `incoai/Qwen3.8-Flash-Next-DFlash2` · `119 GB`)* | `3 / 5 (60%)` | `314,3 s` | `60,6 – 72,6 tok/s` | Domyślny fallback w `config.yaml` oMLX (o `21 GB` lżejszy od `oQ6e`, `2,59–2,71 tok/cykl` z DFlash2). |

> [!TIP]
> **Praca równoległa bez swapu (`58 + 27 = 85 GB` z `192 GB` RAM):**  
> Podczas gdy na Splashu (`:8001` via `:8002`) rezyduje **`qwen4-huihui-hermes`** (~`58 GB`) dla 4 profili Hermesa, na oMLX (`:8000`) może równolegle działać **`Muse-Glimmer-1.5-30B-oQ6e`** (`~27–29 GB`, Tree DFlash `d15`, **`64–87 tok/s`**, 100% poprawny JSON) obsługujący profil **`office`** — całkowicie bez wypychania Qwena4 z pamięci!
>
> 📄 **Pełne case study Qwen4 (okno `1M`, `Looped T=3`, workflow `Plan → Build` i wyniki na Splash `1.9.3-m1`):** 👉 **[Qwen4.md](Qwen4.md)**

---

## 🤖 6 Wyspecjalizowanych Profili Agentów Hermes (`hermes_profiles/`)

Wszystkie 6 profili ma odizolowaną pamięć domenową (`USER.md` / `MEMORY.md`), dedykowany `SOUL.md`, przycięte narzędzia/skille i wspólną zsynchronizowaną bazę modeli (`30 omlx + 13 splash + 1 splash_gui`):

| Profil (UI) | Alias CLI | Domyślny model | Reasoning / Narzędzia | Rola |
| :--- | :--- | :--- | :--- | :--- |
| **`Developer`** *(default)* | `hermes` | `splash/qwen4-huihui-hermes` *(zero-swap)* | `medium` · pełny dostęp | Programowanie, refaktoring, testy, Python/Flask, SQLite WAL + DuckDB, standard `Devel` |
| **`research`** | `research` | `splash/qwen4-huihui-hermes` *(zero-swap)* | `medium` · `READ-ONLY` (bez `computer_use`, `image_gen`, `code_execution`) | R&D, radar MLX/oMLX/Splash/Hermes/OpenCode, audyt bezpieczeństwa `Devel` |
| **`ops`** | `ops` | `splash/qwen4-huihui-hermes` *(zero-swap)* | `medium` · bez `computer_use`, `image_gen` | DevOps/SysAdmin: Mikrus VPS, `port_registry`, Caddy, `systemd`/`LaunchAgent`, K3s/Podman, backupy |
| **`office`** | `office` | `omlx/Muse-Glimmer-1.5-30B-oQ6e` *(równoległy `:8000`)* | `medium` · bez `computer_use`, `image_gen` | Dokumenty, faktury (IKEA/Huzar), OCR PDF/skanów, transkrypcje audio, Obsidian |
| **`Office.pl`** *(`office-pl`)* | `office-pl` | `splash/nemochonk-nano-95b` *(`splash_128g_med`, VLM `1M`)* | `medium` (`--thinking-token-budget 4096`) · bez `computer_use`, `image_gen` | Polski agent biurowo-dokumentowy: faktury VAT, kontrola rachunkowa, surowy JSON/tabele, zwięzła polszczyzna |
| **`assistant`** | `assistant` | `splash/qwen4-huihui-hermes` *(zero-swap)* | `low` *(szybki TTS)* · bez `computer_use`, `code_execution` | Osobisty asystent TTS-friendly: codzienne pytania, poczta/kalendarz, zakupy, kulturalny radar Łodzi |

```bash
# Instalacja wszystkich 6 profili na nowym/istniejącym Macu:
./hermes_profiles/install_profiles.sh

# Instalacja wybranego profilu (np. nowego Office.pl):
./hermes_profiles/install_profiles.sh --only office-pl

# Synchronizacja modeli oMLX/Splash z profilu default do wszystkich profili agentów:
./switch-variant.sh --sync-profiles
```

Pełna dokumentacja profili: 👉 **[hermes_profiles/README.md](hermes_profiles/README.md)**

---

## 🔀 Architektura `llama-swap v287` (`:8002`) → `Splash M1 1.9.3-m1` (`:8001`) + `SplashControl v1.42.0`

Zamiast ręcznego przełączania modeli w GUI, ruchem do silnika Splash zarządza demon **`llama-swap v287`** (`launchd/com.wojcio.llama-swap.plist`, konfiguracja [`launchd/llama-swap-config.yaml`](launchd/llama-swap-config.yaml) z `-watch-config`, `globalTTL: 900s`):

```mermaid
flowchart LR
    OC["OpenCode CLI (:8002)<br/>13 profili (*-opencode LoRA)"] --> LS["llama-swap v287<br/>*:8002 (21 modeli · 1 aktywny)"]
    HM["Hermes Agent (:8002)<br/>13 profili (*-hermes LoRA)"] --> LS
    REM["Laptop (Tailscale)<br/>100.123.37.101:8002"] --> LS
    LS -->|"start/swap 1 procesu"| SP["splash-m1 1.9.3-m1<br/>127.0.0.1:8001"]
    SP -.->|"auto-adopcja live"| GUI["SplashControl v1.42.0 GUI<br/>(autoRecover: false · live tok/s)"]
```

- **21 profili w `llama-swap` (`:8002`):**
  - **8 profili OpenCode (`*-opencode` LoRA z `~/lora/`):** `qwen4-huihui-opencode`, `qwen4-huihui-loop-opencode` (`T=3`), `qwen4-uncensored-opencode`, `qwen4-uncensored-loop-opencode`, `qwen4-official-opencode`, `qwen4-swift-opencode`, `qwen38-27b-opencode`, `inkling2-mini-opencode`.
  - **8 profili Hermes (`*-hermes` LoRA z `~/lora/`):** analogiczny zestaw z adapterami `qwen4-hermes`, `qwen38-27b-hermes`, `inkling2-hermes`.
  - **5 profili wspólnych:** `muse-glimmer-1.5`, `nemochonk-nano-95b` (**`95,3 tok/s`** z `tlwu/NemoChonk-Nano-95B-A7B-DFlash2`), `nemochonk-nano-95b-uncensored` (**`74,4 tok/s`**), `qwen38-flash-next` (z `incoai/Qwen3.8-Flash-Next-DFlash2`) oraz `ternary-bonsai-27b`.
- **3 makra pamięciowo-rozumowaniowe:**
  - `splash_128g`: `--max-memory 128G --max-cache-disk 64G --persistent-cache --idle-release 15m --default-reasoning-effort max --strict-thinking --offline` (dla Qwen4, Muse-Glimmer, Inkling, 27B).
  - `splash_128g_med`: jw., ale **`--default-reasoning-effort medium --thinking-token-budget 4096`** — dedykowane dla `nemochonk-nano-95b*` (ucina overthinking w `<think>`, podnosząc wynik z `3/5` na `4/5`).
  - `splash_152g`: `--max-memory 152G` dla ciężkiego `qwen38-flash-next` (`120 GB`).
- **Pełna adopcja przez `SplashControl v1.42.0`:** aktywny `splash-m1` zawsze startuje na stałym porcie `:8001`, dzięki czemu aplikacja `Splash.app` (z `autoRecover: false`) pokazuje live `tok/s`, wykresy i accepted drafts bez kolizji. Jako awaryjny bezpośredni kanał nadal istnieje provider `splash_gui` (`:8001`) oraz skrypt [`./run-looped-qwen4.sh`](run-looped-qwen4.sh).

---

## 🚀 Nowości i Optymalizacje w `oMLX 0.8.10.dev2` (build `4731`)

Konfiguracja [`settings.json`](settings.json) oraz [`model_settings.json`](model_settings.json) jest w 100% skalibrowana pod **`oMLX 0.8.10.dev2` (build `4731`)**:
- **Fix zawieszania GPU Qwen4 na M2 przed macOS 27 (`#7319`, `#7321`):** stabilna praca Qwen4 na Mac Studio M2 Ultra z macOS 26 Tahoe.
- **Lossless Cache Compression (`cache.cache_compression: true`):** zmniejsza zapisy na SSD i hot cache o **`23–61%`** (szczególnie na sliding-window `Muse-Glimmer`: `-43%` domyślnie / `-61%` z kompresją) bez wpływu na odpowiedzi; zapis w tle `5–8 ms`.
- **`NemoChonk-Nano-95B Uncensored BF16` przyspieszył o `+63–83%` (`#7224`):** optymalizacja BF16 `lm_head` podniosła wynik na M2 Ultra z `30,1–30,6 tok/s` do **`49,0–56,0 tok/s`** (100% czysty JSON).
- **Tree DFlash `d15` dla `Muse-Glimmer-1.5-30B-oQ6e`:** **`64,1–86,6 tok/s`** (`7,32 tok/cykl`), 100% poprawny JSON w profilu `office`.
- **Nowy drafter `incoai/Qwen3.8-Flash-Next-DFlash2` (`1,1 GiB`):** podpięty pod `oQ5e` (`60,6–72,6 tok/s`) i `oQ6e` (**`67,2–88,1 tok/s`**, `3,84 tok/cykl`) oraz pod `qwen38-flash-next` w `llama-swap`.
- **Ulepszenia VLM & narzędzi:** przezroczyste PNG trafiają na białe tło (`#7213`), wieloturowy VLM NemoChonk przetwarza tylko nowe obrazy (`#6935/#7263`), a `single_model_mode` pozostaje `false` na rzecz naszego watchdoga `launchd` (który dodatkowo obsługuje Heavy-Model RAM Guard `>= 155 GiB` i 7-dniowy SSD Cache Pruner).

---

## 📖 Przegląd Rodzin Modeli i Dokumentacja

Szczegółowe tabele wszystkich **32 modeli w oMLX** (`30` w Hermesie + `13` `splash` + `1` `splash_gui` / `21` w `llama-swap`), w tym **24 aktywnych na SSD** i **8 archiwalnych na HDD Seagate (`/Volumes/Seagate_Expansion_Drive/LLM`)**:
- **Rodzina `Qwen4-35B-A3B` (`1M`, VLM, `incoai/Qwen4-35B-A3B-DFlash2`):** `Huihui-oQ8e` (lider codzienny na Splashu z LoRA: `147–275 tok/s`, **5/5**), oficjalny `oQ8e-mtp` (4/4 `--stages all`), `Swift-8bit` (`-56%` `<think>`, `185 tok/s`), `Uncensored-oQ4e` (rekord `178 tok/s` w oMLX / `145+ tok/s` w Splashu), `43GB` text-only.
- **Rodzina Mistral 5 Nano (`95B-A7B`, `1M`, VLM, `tlwu/NemoChonk-Nano-95B-A7B-DFlash2`):** `Preview-oQ4e-mtp` (`54,6 GB`, `95,3 tok/s` w Splashu / `84–96 tok/s` w oMLX, profil `office-pl`) oraz bezstratny `Uncensored-MXFP4-BF16` (`63,4 GB`, `74,4 tok/s` w Splashu / `49–56 tok/s` w oMLX `0.8.10.dev2`).
- **Meta Dense 30B/1M VLM:** `Muse-Glimmer-1.5-30B-oQ6e` (`27–29 GB`, Tree DFlash `d15`, `64–87 tok/s`, równoległy silnik profilu `office`).
- **Qwen3.8 Flash-Next (`256k`, VLM + `incoai/Qwen3.8-Flash-Next-DFlash2`):** `oQ6e-mtp` (`140 GB`, `67–88 tok/s`) oraz `oQ5e-mtp` (`119 GB`, `61–73 tok/s`).
- **Kolos 320B na SSD:** `GLM-5.3-Flash-oQ4e-mtp` (`174,7 GB` + `incoai/GLM-5.3-Flash-DFlash2`, `33,1–40,8 tok/s`, chroniony przez Heavy-Model RAM Guard `>= 155 GiB`).
- **Lekkie, Audio i Specjalistyczne OCR/GUI/Decision:** `Inkling-2-Mini` (`16,3 GB`, `64,5` / `97,9 tok/s` Splash), `gemma-4-12B` (`13 GB`, VLM+Audio), `Ternary-Bonsai-2.5-27B` (`8,3 GB`), `Qwen3.8-27B-Uncensored` (`15 GB`, kompresor Wariantu 2), `UI-Venus-1.5-30B`, `offstage-macos-cua-v2-8b`, `GLM-OCR-8bit` (`221 tok/s`), `Unlimited-OCR-2-8bit` (`170 tok/s`), `granite-docling-v2-2b`, `kev-9b-8bit`.
- **8 modeli `[HDD]`:** `DeepSeek-V4-Flash-0731-MXFP4-MLX`, `ERNIE-5.5-Flash-Preview`, `Hy4-flash-oQ4h-mtp`, `Inkling-Small-mxfp4`, `MiniMax-M3-ConfigI-MLX`, `flint-v1.1-MLX-8bit`, `Laguna-S-2.1-MLX-8bit` oraz (oMLX/OpenCode) `Qwen3.8-27B-FP16_huzar_v1` / `-SPLASH`.

👉 **[Case Study: Qwen4 na oMLX i Splash — 1M Kontekstu & Benchmarki (Qwen4.md)](Qwen4.md)**  
👉 **[Przewodnik Użytkownika, Profile Hermesa & 7 Ról (HowTo_JakUzywac.md)](HowTo_JakUzywac.md)**  
👉 **[Konfiguracja Techniczna Modeli, llama-swap & Linki HF (konfiguracja-modeli.md)](konfiguracja-modeli.md)**

---

## ⚡ Warianty Kompresora, Instalacja i Narzędzia CLI

### Dwa warianty kompresji kontekstu (`./switch-variant.sh`)
1. **Wariant 1 (Domyślny / Zero-Swap Dynamic):** `auxiliary.compression.provider: auto`, `model: ''` — kompresję wykonuje aktualny model sesji (0s narzutu, 100% RAM dla aktywnego modelu, obowiązkowy dla gigantów `>150 GB`).
2. **Wariant 2 (Dual-Model Resident):** przypięty w RAM (`is_pinned: true`) kompresor `Qwen3.8-27B-Uncensored-MLX-SPLASH` (`~15 GB`, `80,5–118,0 tok/s`).

```bash
# Przełączenie wariantu (automatycznie synchronizuje też wszystkie 6 profili Hermesa):
./switch-variant.sh 1
./switch-variant.sh 2

# Tryb zdalny na laptopie (podmienia :8000, :8001 i :8002 na OMLX_IP z pliku .env via Tailscale):
./switch-variant.sh 1 --remote

# Wyłącznie synchronizacja listy modeli oMLX/Splash do wszystkich profili agentów:
./switch-variant.sh --sync-profiles
```

### Instalacja na nowym Macu & zarządzanie dyskiem SSD/HDD
```bash
# Kreator nowego środowiska (podgląd planu: --dry-run):
./install.sh --dry-run

# Audyt i bezpieczna migracja rzadko używanych modeli z SSD na HDD Seagate:
./move_from_SSD_to_HDD.sh --check
./move_from_SSD_to_HDD.sh
```

> [!TIP]
> **Własny serwer zdalny?** Skopiuj `.env.example` do `.env` i wpisz własne `OMLX_IP` oraz `OMLX_API_KEY`. Plik `.env` oraz prawdziwe klucze API nigdy nie są wersjonowane w repozytorium.

---

## 📁 Zawartość repozytorium

- **[`hermes_profiles/`](hermes_profiles/README.md)** – Wersjonowane definicje wszystkich **6 profili Hermes Agent** (`Developer`, `research`, `ops`, `office`, `office-pl`, `assistant`: `SOUL.md`, `profile.yaml`, skrypty i skille) + instalator [`install_profiles.sh`](hermes_profiles/install_profiles.sh).
- **[`launchd/`](launchd/)** – Konfiguracja i usługi `launchd`:
  - [`llama-swap-config.yaml`](launchd/llama-swap-config.yaml) i [`com.wojcio.llama-swap.plist`](launchd/com.wojcio.llama-swap.plist) — proxy `llama-swap v287` (`*:8002` → `splash-m1 :8001`, 21 modeli, makra `splash_128g` / `splash_128g_med` / `splash_152g`),
  - [`omlx-single-model-guard.py`](launchd/omlx-single-model-guard.py) i [`com.hermes.omlx-single-model-guard.plist`](launchd/com.hermes.omlx-single-model-guard.plist) — watchdog co **15s** (Single-Model Guard, **Heavy-Model RAM Guard `>= 155 GiB`**, `SplashControl` self-heal oraz 7-dniowy SSD Cache Pruner),
  - [`com.wojcio.iogpu-wired-limit.plist`](launchd/com.wojcio.iogpu-wired-limit.plist) — podniesienie limitu GPU Metal (`iogpu.wired_limit_mb=186777` / `186 GB`).
- **[`Qwen4.md`](Qwen4.md)** – Case study `Qwen4-35B-A3B`: okno `1M`, `Looped T=3`, `Plan → Build` 100% offline oraz wyniki head-to-head na `Splash 1.9.3-m1` + LoRA.
- **[`HowTo_JakUzywac.md`](HowTo_JakUzywac.md)** – Przewodnik obsługi Hermesa (6 profili + CLI), `llama-swap` oraz dobór modeli dla 7 ról.
- **[`konfiguracja-modeli.md`](konfiguracja-modeli.md)** – Pełna dokumentacja techniczna **32 modeli oMLX**, **21 profili `llama-swap`**, drafterów DFlash2, adapterów LoRA oraz historii benchmarków.
- **[`skill_kompresor.md`](skill_kompresor.md)** – Architektura kompresji kontekstu (Wariant 1 Zero-Swap vs Wariant 2 Dual-Model).
- **[`GEMINI.md`](GEMINI.md)** – Dziennik techniczny i instrukcje kontekstowe projektu.
- **[`SESJA_KONTEKST.md`](SESJA_KONTEKST.md)** – Archiwalny zapis pierwotnej sesji projektowej (sierpień–listopad 2026).
- **[`config.yaml`](config.yaml)** / `config.variant1-*.yaml` / `config.variant2-*.yaml` – Szablony konfiguracji Hermes Agent (`30 omlx + 13 splash + 1 splash_gui`).
- **[`model_settings.json`](model_settings.json)** / `model_settings.variant*.json` / **[`settings.json`](settings.json)** / **[`model_profiles.json`](model_profiles.json)** – Konfiguracja oMLX `0.8.10.dev2` (`cache_compression: true`, `DFlash2`, `186 GB` sufit RAM).
- **[`switch-variant.sh`](switch-variant.sh)**, **[`install.sh`](install.sh)**, **[`run-looped-qwen4.sh`](run-looped-qwen4.sh)**, **[`move_from_SSD_to_HDD.sh`](move_from_SSD_to_HDD.sh)** / `.py`, **[`omlx_bench.sh`](omlx_bench.sh)** + **[`bench_tasks/canitedit/`](bench_tasks/canitedit/)**.
- **[`terminals/`](terminals/)** – Zmigrowane konfiguracje 6 zakładek roboczych dla **Ghostty** (`183 MB` RAM) i **iTerm2** (`256 MB` RAM).
- **[`profiles/m1-ultra-64gb-designer/`](profiles/m1-ultra-64gb-designer/README.md)** – Osobny, samowystarczalny instalator dla stanowiska grafika (Mac Studio M1 Ultra 64 GB).
