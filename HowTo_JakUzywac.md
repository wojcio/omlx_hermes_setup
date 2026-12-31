# Przewodnik Użytkownika: Jak i Do Czego Używać Hermesa z Modelami oMLX i Splash

Praktyczna instrukcja obsługi agenta **Hermes (`v1.1.2`, schemat `v61`, 6 profili agentów)** współpracującego z lokalnym serwerem **oMLX (`0.8.10.dev2`, build `4731`, port `:8000`, `cache_compression: true`)**, dynamicznym proxy **`llama-swap v287`** (`*:8002` → `:8001`, **21 profili Splash** z 6 adapterami PEFT LoRA z `harness-hub`) oraz silnikiem **Splash M1 (`1.9.3-m1` / `SplashControl v1.42.0`, port `:8001`)** na Apple Silicon (Mac Studio M2 Ultra 192 GB Unified Memory, limit GPU Metal **`186 GB`**). Dokument zawiera ściągawkę profili i komend CLI, opis **13 profili `splash/*` w Hermesie** oraz dobór modeli z bazy **30 modeli `omlx` + 13 `splash` + 1 `splash_gui` w Hermesie (`32 + 13 + 1` w OpenCode)** pod kątem 7 ról.

---

## 1. Szybki Start – 6 Profili Hermesa i Komendy CLI

### Najwygodniejszy start: 6 gotowych profili agentów
Na co dzień nie musisz ręcznie podawać flagi `-m` — w systemie działa **6 wyspecjalizowanych profili Hermesa** z odizolowaną pamięcią, przyciętymi narzędziami i automatycznym routingiem do Splash (`:8002`) lub równoległego oMLX (`:8000`):

```bash
hermes          # Developer (default) -> splash/qwen4-huihui-hermes (8-bit, zero-swap, 147–275 tok/s, 5/5 PASS)
research        # R&D (READ-ONLY)     -> splash/qwen4-huihui-hermes (zero-swap, audyt & radar stacku)
ops             # DevOps / SysAdmin   -> splash/qwen4-huihui-hermes (zero-swap, Mikrus, Caddy, launchd)
office          # Biuro / OCR / Audio -> omlx/Muse-Glimmer-1.5-30B-oQ6e (równoległy :8000, 64–87 tok/s)
office-pl       # Office.pl (PL/VLM)  -> splash/nemochonk-nano-95b (medium + 4096 think budget, 81–137 tok/s)
assistant       # Asystent TTS        -> splash/qwen4-huihui-hermes (zero-swap, reasoning_effort: low)
```

> 💡 **Dlaczego `office` działa na oMLX, a 4 profile na Splashu?** `qwen4-huihui-hermes` (`~58 GB` na Splash `:8001`) + `Muse-Glimmer-1.5-30B-oQ6e` (`~27–29 GB` na oMLX `:8000`) zajmują razem tylko **`~85 GB` z `192 GB` RAM** — działają równolegle bez przeładowywania modeli!

### Uruchamianie sesji z ręcznie wybranym modelem
Aby uruchomić Hermesa jednorazowo na konkretnym modelu (przez `splash` `:8002` lub `omlx` `:8000`), użyj `--provider` i `-m`:

```bash
# 🏆 Lider codzienny na Splash (:8002): Qwen4 Huihui 8-bit + Hermes LoRA + DFlash2 (5/5 PASS, 147–275 tok/s)
hermes --provider splash -m qwen4-huihui-hermes

# 🇵🇱 Mistral 5 Nano 95B/1M na Splash (:8002, makro splash_128g_med: medium + 4096 think budget, 81–137 tok/s)
hermes --provider splash -m nemochonk-nano-95b

# 🔓 Mistral 5 Nano Uncensored BF16 na Splash (:8002: 74,4 tok/s) lub w oMLX (:8000: 49–56 tok/s po fixie #7224)
hermes --provider splash -m nemochonk-nano-95b-uncensored
hermes --provider omlx -m NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP

# ⚡ Szybki Qwen4 Swift (-56% <think>) przez Splash (:8002) lub oMLX (:8000)
hermes --provider splash -m qwen4-swift-hermes

# ✨ Równoległy Meta Dense 30B/1M (Tree DFlash d15, 64–87 tok/s, 100% JSON)
hermes --provider omlx -m Muse-Glimmer-1.5-30B-oQ6e

# 🧠 Qwen3.8-Flash-Next 6-bit + nowy DFlash2 w oMLX (140 GB, 67–88 tok/s — szybszy niż oQ5e!)
hermes --provider omlx -m Qwen3.8-Flash-Next-oQ6e-mtp

# 🏛️ Kolos 320B MoE w 4-bit + DFlash2 (174,7 GB RAM, 33,1–40,8 tok/s, chroniony przez Heavy-Model RAM Guard)
hermes --provider omlx -m GLM-5.3-Flash-oQ4e-mtp
```

### Zmiana modelu i parametrów w trakcie rozmowy
W otwartej sesji czatu Hermesa możesz w każdej chwili przełączyć model bez utraty historii rozmowy:
* `/model` – otwiera interaktywne menu wyboru modelu lub pozwala wpisać nazwę, np.:
  ```text
  /model Muse-Glimmer-1.5-30B-oQ6e
  ```
* **Poziom rozumowania (`--reasoning`):** Możesz sterować głębokością myślenia (`<think>`):
  ```bash
  hermes -m DeepSeek-V4-Flash-0731-MXFP4-MLX --reasoning high
  ```
  > 💡 **Wskazówka dla `GLM-5.3-Flash-oQ4e-mtp`:** jego szablon `chat_template.jinja` rozpoznaje wyłącznie poziomy `low` i `high` — każda inna wartość (w tym domyślne w Hermesie `medium`) przełącza model w tryb **`Max`**, w którym potrafi generować 6k–12k+ tokenów samego `<think>`. Gdy zależy Ci na zwięźlejszym rozumowaniu, użyj jawnie `--reasoning high` lub `--reasoning low`.
* **Praca na bezpiecznej kopii repozytorium (`--worktree`):** Idealne przy dużych refaktoringach:
  ```bash
  hermes -m Qwen4-35B-A3B-oQ8e-mtp --worktree
  ```

### Dynamiczny Routing Splash (`llama-swap v287` `:8002` → `Splash 1.9.3-m1` `:8001`) — który profil wybrać?
Zamiast ręcznego przełączania modeli w GUI, **`llama-swap v287`** (`*:8002`) automatycznie uruchamia i podmienia wybrany model **`splash-m1 1.9.3-m1`** na stałym porcie **`:8001`** (dzięki czemu `SplashControl v1.42.0` z `autoRecover: false` automatycznie go adoptuje i pokazuje live `tok/s`). W Hermesie provider `splash` udostępnia **13 profili** (OpenCode ma bliźniacze 13 z adapterami `*-opencode`, łącznie **21 modeli w `llama-swap`**; awaryjny bezpośredni port `:8001` to `splash_gui/default`):

| Profil w Hermesie (`--provider splash -m ...`) | Kwant / Adaptery (`~/lora/`) | RAM (Splash) | Makro / Reasoning | Kiedy wybierać? |
| :--- | :--- | :---: | :---: | :--- |
| **`qwen4-huihui-hermes`** *(domyślny 4 profili)* | 8-bit `oQ8e` + `qwen4-hermes` LoRA + DFlash2 | ~`58 GB` | `splash_128g` (`max`) | **Numer 1 do wszystkiego** (**5/5 PASS** w `63,7 s`, **`147–275 tok/s`**), VLM `1M`, bez odmów. |
| **`qwen4-huihui-loop-hermes`** | jw. + `loop-qwen4-t3` (`72` warstwy) | ~`58 GB` | `splash_128g` (`max`) | Głębsze rozumowanie wielowarstwowe (`T=3`) bez zmiany kwantu. |
| **`qwen4-uncensored-hermes`** *(+ `-loop-hermes`)* | 4-bit `oQ4e` + `qwen4-hermes` LoRA + DFlash2 | ~`20–34 GB` | `splash_128g` (`max`) | Lżejszy wariant VLM `1M` (`145+ tok/s`), gdy potrzebujesz więcej wolnego RAM. |
| **`qwen4-official-hermes`** | Oficjalny 8-bit `oQ8e` Alibaby + LoRA | ~`58 GB` | `splash_128g` (`max`) | Czyste, nieabliterowane wagi Alibaby do recenzji i wymagającej logiki. |
| **`qwen4-swift-hermes`** | 8-bit UkisAI (`-54%` `<think>`) + LoRA | ~`58 GB` | `splash_128g` (`max`) | Krótkie, natychmiastowe myślenie przy zachowaniu pełnego 8-bit VLM. |
| **`nemochonk-nano-95b`** *(profil `office-pl`)* | Mistral 5 Nano 95B `oQ4e` + `tlwu/DFlash2` | ~`55 GB` | **`splash_128g_med`** (`medium`, limit `4096`) | **Polszczyzna, biuro, faktury JSON, VLM `1M`** (**4/5 PASS**, **`81–137 tok/s`**, śr. `95,3 tok/s`). |
| **`nemochonk-nano-95b-uncensored`** | Mistral 5 Nano MXFP4+BF16 + `tlwu/DFlash2` | ~`63 GB` | **`splash_128g_med`** (`medium`, limit `4096`) | Bezstratne BF16 dense/Vision bez cenzury (**`74,4 tok/s`** w Splashu vs `49–56` w oMLX). |
| **`muse-glimmer-1.5`** / **`inkling2-mini-hermes`** / **`qwen38-27b-hermes`** / **`qwen38-flash-next`** / **`ternary-bonsai-27b`** | DFlash2 / LoRA wg profilu | `8 – 120 GB` | `splash_128g` / `splash_152g` | Specjalistyczne alternatywy (Dense 30B, lekki 16 GB, 27B, 120 GB Flash-Next + DFlash2, 8 GB 2-bit). |

### Przełączanie Wariantów Kompresji i Serwera (`switch-variant.sh`)
W katalogu konfiguracyjnym (`~/Desktop/Devel/omlx_hermes_config`) znajduje się skrypt zarządzający zachowaniem pamięci i kompresora kontekstu:

```bash
# Wariant 1 (Domyślny / Zero-Swap): Kompresję wykonuje aktualnie załadowany model sesji (0s opóźnienia)
./switch-variant.sh 1

# Wariant 2 (Dual-Model): Model główny + przypięty w RAM Qwen 27B Splash (~15 GB) jako szybki kompresor
./switch-variant.sh 2

# Praca zdalna poza domem / z laptopa (automatycznie łączy się z Mac Studio przez Tailscale VPN)
./switch-variant.sh 1 --remote

# Synchronizacja modeli oMLX i Splash z profilu default do wszystkich profili agentów (~/.hermes/profiles/*)
# (przydatne od razu po utworzeniu nowego agenta w Hermesie lub po dodaniu nowych modeli)
./switch-variant.sh --sync-profiles
```

### Audyt Użycia i Oszczędzanie Miejsca na SSD (`move_from_SSD_to_HDD.sh`)
Narzędzie bada historię użycia modeli w logach oMLX oraz bazie Hermesa, proponując bezpieczne przeniesienie nieużywanych modeli z SSD na zewnętrzny dysk USB-C (`/Volumes/Seagate_Expansion_Drive/LLM`):

```bash
# Szybki podgląd kandydatów (dry-run, domyślnie >14 dni bezczynności)
./move_from_SSD_to_HDD.sh --check

# Sprawdzenie kandydatów nieużywanych od ponad 30 dni
./move_from_SSD_to_HDD.sh --days 30 --check

# Interaktywne menu wyboru i bezpieczna migracja (z symlinkowaniem i odświeżeniem oMLX)
./move_from_SSD_to_HDD.sh
```

---

## 2. Dobór Modeli pod Kątem Ról (Use Cases)

Poniżej znajduje się zestawienie **7 ról użytkowników** wraz z przypisaniem najlepszych modeli spośród **30 modeli `omlx` + 13 `splash` (`:8002`) + 1 `splash_gui` (`:8001`) w Hermesie (`32 + 13 + 1` w OpenCode)**.

```mermaid
flowchart TD
    Roles["Role Użytkowników w Hermesie"]

    Roles --> Dev["👨‍💻 Programista<br/>🏆 Qwen4-oQ8e / Swift-Qwen4 / NemoChonk-95B / Muse-Glimmer / GLM-5.3"]
    Roles --> UI["🎨 UI Designer<br/>UI-Venus-1.5-30B / offstage-macos-cua-v2 / Muse-Glimmer / Qwen4 VLM"]
    Roles --> Web["🌐 Web Developer<br/>🏆 Qwen4-oQ8e (1M VLM) / Swift-Qwen4 / Muse-Glimmer / Inkling-2-Mini"]
    Roles --> Ops["⚙️ DevOps / SysAdmin<br/>🏆 Qwen4-oQ8e (1M logów!) / NemoChonk-95B (1M) / Inkling-2-Mini / kev-9b"]
    Roles --> Sec["🛡️ Security Manager<br/>🔓 Huihui-Qwen4-oQ8e / Qwen4-Uncensored-oQ4e / Qwen4-43GB / NemoChonk-Uncensored"]
    Roles --> User["🧑‍💼 Zwykły Użytkownik<br/>🏆 Swift-Qwen4 / Splash default (T=3) / NemoChonk-95B / Gemma-4-12B (Audio)"]
    Roles --> Office["🗂️ Sekretarka Biura<br/>GLM-OCR-8bit / Unlimited-OCR-2-8bit / granite-docling-v2 / Gemma-4-12B (Audio)"]
```

---

### 👨‍💻 Rola 1: Programista (Backend, Architektura, Algorytmy, Refaktoring)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **🏆 Lider: duże projekty, refaktoring, trudne algorytmy (Okno 1M)** | **`Qwen4-35B-A3B-oQ8e-mtp`** | **Absolutny lider konfiguracji:** pełny 8-bit `oQ8e` MoE VLM (`58.8 GB` RAM, pełne okno **`1M`** w `~70 GB` łącznie!), **4/4 PASS** w `--stages all` (`401.4s`, szczyt **`156.5 tok/s`** z `incoai` DFlash2). |
| **⚡ Szybki coding bez „overthinkingu” (`-56.6%` `<think>`, 1M)** | **`Swift-Qwen4-35B-A3B-MLX-8bit`** | Pełny 8-bit VLM (`57.6 GB` RAM) dotrenowany przez UkisAI: **`1.85×` szybszy** w kodowaniu (`7.34s` vs `13.59s`) i **`185.0 tok/s`** na ekstrakcji JSON. |
| **🔥 Duży model 95B/1M (Mistral 5 Nano, świetny PL)** | **`nemochonk-nano-95b`** *(Splash)* / **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | 95.2B MoE / 6.7B akt. w MXFP4 (`54.6 GB` RAM, `1M`, VLM): **`95,3 tok/s` śr.** (`81–137 tok/s`, **4/5 PASS** na `medium`) w `Splash 1.9.3-m1` + `tlwu/DFlash2` oraz `84–96 tok/s` w oMLX. |
| **✨ Gęsty 30B/1M (Meta Dense + Tree DFlash)** | **`Muse-Glimmer-1.5-30B-oQ6e`** | Gęsty 30B 6-bit iMatrix (`27–29 GB` RAM z Tree DFlash `d15`): **`64,1–86,6 tok/s`** na `oMLX 0.8.10.dev2` (100% JSON, równoległy silnik profilu `office`). |
| **Najcięższe problemy algorytmiczne i druga opinia (320B MoE)** | **`GLM-5.3-Flash-oQ4e-mtp`** *(SSD)* / **`ERNIE-5.5-Flash-Preview`** *(`[HDD]`)* | `GLM-5.3` (`174.7 GB` RAM + `incoai/GLM-5.3-Flash-DFlash2`: **`33.1–40.8 tok/s`**, `86.6–92.9%` akceptacji) bezbłędnie zdaje najtrudniejsze zadania (`bugfix_dpll`). |
| **Planowanie architektoniczne (6-bit VLM)** | **`Qwen3.8-Flash-Next-oQ6e-mtp`** | Domyślny agent `plan` w OpenCode (`141.1 GB` RAM, `60.3–100.3 tok/s`) współpracujący z egzekutorem `Qwen4-35B-A3B-oQ8e-mtp`. |

**Przykładowe użycie:**
```bash
# Praca na dużym repozytorium z liderem 1M kontekstu
hermes -m Qwen4-35B-A3B-oQ8e-mtp -z "Przeanalizuj całe repozytorium, znajdź wyścigi wątków w worker.py i zaproponuj refaktoring z testami pytest."

# Szybka iteracja algorytmiczna bez długiego myślenia
hermes -m Swift-Qwen4-35B-A3B-MLX-8bit -z "Napisz parser strumieniowy CSV w Pythonie z obsługą dużych plików i testami unittest."
```

---

### 🎨 Rola 2: UI Designer (Analiza Interfejsów, UX, Design Systems, Makiety)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **Analiza screenshotów UI, audyt UX, lokalizacja elementów** | **`UI-Venus-1.5-30B-A3B-qx86-hi-mlx`** | Specjalizowany model Qwen 3 VL MoE (~`30 GB` RAM, **`54.7 tok/s`**) wytrenowany do rozumienia interfejsów, hierarchii komponentów i WCAG. |
| **Natywne GUI grounding na macOS** | **`offstage-macos-cua-v2-8b-mlx-8bit`** | Lekki `qwen3_vl` 8B (`9.26 GB` RAM, **`61.6 tok/s`**) wyspecjalizowany w dokładnym wskazywaniu elementów okien macOS. |
| **Lekki asystent UX i recenzja makiet w pętli** | **`Muse-Glimmer-1.5-30B-oQ6e`** / **`Inkling-2-Mini-oQ4e-mtp`** | Szybkie modele VLM (`29.2 GB` / `16.3 GB` RAM, `60–65 tok/s` lub `97.9 tok/s` w `-SPLASH`) do przejrzystych audytów UX. |

**Przykładowe użycie:**
```bash
hermes -m UI-Venus-1.5-30B-A3B-qx86-hi-mlx -z "Przeanalizuj plik ./mockup_dashboard.png pod kątem hierarchii informacji, kontrastu CTA oraz spójności odstępów."
```

---

### 🌐 Rola 3: Web Developer (Full-Stack, React/Next.js, Tailwind CSS, Design-to-Code)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **🏆 Full-Stack + podgląd screenshotów na całym repo (Okno 1M)** | **`Qwen4-35B-A3B-oQ8e-mtp`** / **`Swift-Qwen4-35B-A3B-MLX-8bit`** | Natywne VLM z oknem **1M tokenów** i tempem **`103–185 tok/s`** — widzą jednocześnie frontend, backend i zrzuty ekranu z przeglądarki. |
| **Konwersja makiety na kod (Screenshot-to-Code)** | **`UI-Venus-1.5-30B-A3B-qx86-hi-mlx`** | Najdokładniej odwzorowuje układ przestrzenny z obrazka na strukturę DOM i klasy CSS/Tailwind. |
| **Szybkie iteracje frontendowe + wizja** | **`Muse-Glimmer-1.5-30B-oQ6e`** / **`Inkling-2-Mini-oQ4e-mtp-SPLASH`** | Gęsty 30B VLM (`60–63.6 tok/s`) lub ultralekki `Inkling-2-Mini` (`97.9 tok/s` na Splash). |

---

### ⚙️ Rola 4: DevOps / SysAdmin (Infrastruktura, Docker, K8s, CI/CD, Analiza Logów)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **🏆 Analiza gigantycznych logów i manifestów K8s/Terraform (Okno 1M!)** | **`Qwen4-35B-A3B-oQ8e-mtp`** / **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | Pełny **1 milion tokenów lokalnie** (`~70 GB` RAM przy 1M dla Qwen4) w tempie **`84–156 tok/s`** — pozwala wczytać całe logi bez dzielenia. |
| **Szybkie pętle diagnostyczne w CLI, automatyzacja zadań** | **`Inkling-2-Mini-oQ4e-mtp`** / **`-SPLASH`** | Tylko **`16.3 GB` RAM**, **`64.5 tok/s`** z natywnym `DFlash2` (**3/3 PASS**) lub **`97.9 tok/s`** w wariancie `-SPLASH`. |
| **Triage alertów / klasyfikacja JSON (deterministyczne `temp=0.0`)** | **`kev-9b-8bit`** | Skalibrowany klasyfikator `Qwen3.5-9B` (`8.99 GB` RAM, bez `<think>`, TTFT **`0.28s`**) do szybkiej kategoryzacji zdarzeń i logów. |

---

### 🛡️ Rola 5: Security Manager / Pentester (Audyt Bezpieczeństwa, Red/Blue Team, DevSecOps)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **🏆 Pełny 8-bit Uncensored VLM (1M, Splash `T=3` lub oMLX)** | **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | Identyczna 8-bitowa precyzja i wizja jak oficjalny Qwen 4 (`58.6 GB` RAM, `147.2 tok/s` w oMLX; **4/4 PASS** w Splash `T=3`), bez odmów. |
| **⚡ Rekord prędkości Uncensored VLM (`178.4 tok/s`, 1M)** | **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** | Domyślny model w SplashControl (`~20 GB` RAM w Splashu / `34 GB` w oMLX), zachowana wizja VLM, **3/3 PASS** (`bugfix_fs` `19.9s`). |
| **Zwięzły tekst/kod bez cenzury (mieszany 4/5/6/8-bit, text-only)** | **`Qwen4-35B-A3B-abliterated-MLX-43GB`** | `40.1 GiB` dysk, brak wizji, **3/3 PASS** w `140.1s` (najmniejsza liczba tur: `11`). |
| **Duży Uncensored 95B/1M (bezstratne BF16 dense/Vision)** | **`NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP`** | `63.4 GB` RAM, pełne BF16 dla `lm_head`/attention/Vision + MXFP4 dla ekspertów (`30.1–30.6 tok/s`, MTP do `92.5%`). |
| **Błyskawiczne zapytania 27B bez cenzury (Splash Engine)** | **`Qwen3.8-27B-Uncensored-MLX-SPLASH`** | ~`15 GB` RAM, **`80.5 tok/s` śr. / `118.0` szczyt**, **3/3 PASS**. |

---

### 🧑‍💼 Rola 6: Zwykły Użytkownik (Everyday User – Asystent Codzienny, Nauka, Research)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **🏆 Szybki asystent 1M bez długiego czekania** | **`assistant`** (`splash/qwen4-huihui-hermes`, `reasoning: low`) / **`qwen4-swift-hermes`** | Natychmiastowe odpowiedzi TTS-friendly w trybie zero-swap na `Splash 1.9.3-m1` (`147–275 tok/s`) albo `Swift` (`-56%` `<think>`). |
| **Naturalny język polski i szeroka wiedza ogólna (95B/1M)** | **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | `54.6 GB` RAM, `84–96 tok/s`, świetna polszczyzna i obsługa obrazów. |
| **Domyślny flagowiec do wszystkiego** | **`Qwen3.8-Flash-Next-oQ5e-mtp`** | Domyślny model startowy Hermesa (`~119.9 GB` RAM, `67.5–97 tok/s`). |
| **Asystent głosowy i audio (Any-to-Any)** | **`gemma-4-12B-it-oQ8e-mtp`** | Natywna obsługa tekstu, obrazu i **audio** (`13.0 GB` RAM, **`51.4–68.4 tok/s`**). |

---

### 🗂️ Rola 7: Sekretarka Biura / Office Manager (Faktury, OCR Dokumentów, Audio i Pisma)

| Zastosowanie | Rekomendowany Model | Dlaczego ten model? |
| :--- | :--- | :--- |
| **⚡ Najszybszy OCR tekstu ze skanów i zdjęć (`221.1 tok/s`)** | **`GLM-OCR-8bit`** | Ultralekki 1.1B VLM OCR (**`1.51 GB` RAM**, `128k`, ładowanie `1.3s`, prompt `"Text Recognition:"`). |
| **🧾 Faktury, wielostronicowe PDF z układem i bounding-boxami** | **`Unlimited-OCR-2-8bit`** | Baidu Unlimited-OCR v2 (**`3.72 GB` RAM**, `128k`, TTFT **`0.25s`**, **`170.1 tok/s`**, format `<PAGE><BLOCK>`). |
| **📄 Konwersja dokumentów do DocLang (tabele, wzory, layout)** | **`granite-docling-v2-2b-mlx`** | Oficjalny port MLX IBM (**`2.85 GB` RAM**, `128k`, `49.9 tok/s`). |
| **🎙️ Transkrypcja nagrań ze spotkań i notatek głosowych** | **`gemma-4-12B-it-oQ8e-mtp`** | Natywny moduł **Audio** (`13.0 GB` RAM, `51.4–68.4 tok/s`) — zamienia nagrania bezpośrednio w protokoły. |
| **Analiza wielostronicowych umów i całych teczek (1M)** | **`Swift-Qwen4-35B-A3B-MLX-8bit`** / **`Qwen4-35B-A3B-oQ8e-mtp`** | `1M` kontekstu i **`185.0 tok/s`** na ekstrakcji JSON z faktur PLN. |

---

## 3. Wielka Ściąga: Katalog Modeli w Hermesie (`13` Splash `:8002` + `30` oMLX `:8000`, `32` w oMLX)

| # | Nazwa Modelu (`hermes -m ...`) | Kategoria | Okno | RAM | Vision | Kiedy wybierać? |
| :-: | :--- | :--- | :---: | :---: | :---: | :--- |
| S | **`--provider splash -m <profil>`** *(13 profili `llama-swap :8002` + `splash_gui/default`)* | 🔀 **Splash `1.9.3-m1` + LoRA** | **1M** | `20–63 GB` | Zależy od modelu | Główna ścieżka dzienna: **`qwen4-huihui-hermes`** (**5/5**, `147–275 tok/s`), **`nemochonk-nano-95b`** (`medium`, **4/5**, `81–137 tok/s`), `qwen4-swift-hermes`, `muse-glimmer-1.5` i inne (auto-swap `:8002` → `:8001`). |
| 1 | **`Qwen4-35B-A3B-oQ8e-mtp`** | 🏆 **Lider 1M (oficjalny Q8)** | **1M** | ~58.8 GB | **Tak** | Czyste wagi Alibaby 8-bit + `incoai` DFlash2, **4/4 PASS** (`401.4s`, szczyt **`156.5 tok/s`**), `1M` w `~70 GB` RAM. |
| 2 | **`Swift-Qwen4-35B-A3B-MLX-8bit`** | ⚡ **Szybki 8-bit (`-54%` think)** | **1M** | ~57.6 GB | **Tak** | Post-training UkisAI eliminujący overthinking (`1.85×` szybciej w kodowaniu, **`185.0 tok/s`** na JSON; też w Splashu `qwen4-swift-*`). |
| 3 | **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | 🥇 **Lider Codzienny 8-bit Abliterated** | **1M** | ~58.6 GB | **Tak** | Technicznie bliźniaczy do oficjalnego `oQ8e` (VLM + MTP), bez odmów; w Splash `1.9.3-m1` + LoRA: **5/5 PASS** w `63,7 s` (**`147–275 tok/s`**). |
| 4 | **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** | 🔓 **Rekord `178 tok/s` (4-bit)** | **1M** | ~34.0 GB | **Tak** | Najlżejszy Qwen 4 z wizją, **3/3 PASS** (`141.2s`), `145+ tok/s` na Splash `1.9.3-m1`. |
| 5 | **`Qwen4-35B-A3B-abliterated-MLX-43GB`** | 🔓 **Mieszany 4/5/6/8-bit** | **1M** | ~41.7 GB | **Nie** | Zwięzły text-only abliterated (**3/3 PASS** w `140.1s`, tylko `11` tur, bez wizji). |
| 6 | **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | 🇵🇱 **Mistral 5 Nano 95B/1M (`office-pl`)** | **1M** | ~54.6 GB | **Tak** | MXFP4 + `tlwu/DFlash2`: **`95,3 tok/s`** śr. (`81–137 tok/s`, **4/5 PASS** na `medium`) w Splashu / `84–96 tok/s` w oMLX; wzorowa polszczyzna i JSON. |
| 7 | **`NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP`** | 🔓 **Mistral 5 Nano Uncensored** | **1M** | ~63.4 GB | **Tak** | MXFP4 + bezstratne BF16: **`49,0–56,0 tok/s`** w `oMLX 0.8.10.dev2` (`+63–83%` po fixie `#7224`) i **`74,4 tok/s`** w `Splash 1.9.3-m1`. |
| 8 | **`Muse-Glimmer-1.5-30B-oQ6e`** | ✨ **Meta Dense 30B/1M (`office`)** | **1M** | ~27–29 GB | **Tak** | 6-bit iMatrix + Tree DFlash `d15` w `oMLX 0.8.10.dev2`: **`64,1–86,6 tok/s`**, 100% JSON, `-61%` zapisów SSD z `cache_compression: true`; działa równolegle obok Splasha! |
| 9 | **`Qwen3.8-Flash-Next-oQ5e-mtp`** | ⭐ **Domyślny fallback oMLX** | 256k | ~119.1 GB | **Tak** | `oQ5e` + `incoai/Qwen3.8-Flash-Next-DFlash2`: **`60,6–72,6 tok/s`** (`2,59–2,71 tok/cykl`, `3/5 PASS` w `314,3 s`). |
| 10 | **`Qwen3.8-Flash-Next-oQ6e-mtp`** | 🧠 **Agent `plan` OpenCode (6-bit)** | 256k | ~140.0 GB | **Tak** | `oQ6e` + `incoai/Qwen3.8-Flash-Next-DFlash2`: **`67,2–88,1 tok/s`** (`3,84 tok/cykl`, `3/5 PASS` w `287,3 s` — szybszy niż `oQ5e`!). |
| 11 | **`GLM-5.3-Flash-oQ4e-mtp`** | 🏛️ **Kolos 320B MoE (SSD)** | 256k | ~174.7 GB | **Tak** | 320B MoE + `incoai/GLM-5.3-Flash-DFlash2` (`33.1–40.8 tok/s`, TTFT `0.16–0.22s`). |
| 12 | **`Inkling-2-Mini-oQ4e-mtp`** | ⚡ **Lekki VLM (natywny DFlash2)** | 256k | ~16.3 GB | **Tak** | **3/3 PASS**, **`64.5 tok/s`**, DFlash2 do `95.4%`. |
| 13 | **`Inkling-2-Mini-oQ4e-mtp-SPLASH`** | ⚡ **Lekki VLM (Splash w oMLX)** | 256k | ~23.1 GB | **Tak** | `external_engine: splash`, **3/3 PASS**, **`97.9 tok/s` śr.** (`100.0 tok/s` @70.8k). |
| 14 | **`gemma-4-12B-it-oQ8e-mtp`** | 🎙️ **Any-to-Any (VLM + Audio)** | 256k | ~13.0 GB | **Tak (+Audio)** | Przetwarzanie nagrań audio, obrazu i tekstu (**`51.4–68.4 tok/s`**). |
| 15 | **`Ternary-Bonsai-2.5-27B-mlx-2bit`** | 🪶 **Ultralekki 27B Hadamard** | 256k | ~8.26 GB | **Tak** | Pełny 27B VLM w zaledwie `8.26 GB` RAM (`30.1 tok/s`). |
| 16 | **`Qwen3.8-27B-Uncensored-MLX-SPLASH`** | ⚡ **Splash 27B / Kompresor W2** | 256k | ~15 GB | Nie | `external_engine: splash` + DFlash2, **`80.5 tok/s` śr. / `118.0` szczyt**; przypięty kompresor Wariantu 2. |
| 17 | **`Qwen3.8-27B-Uncensored-MLX`** | 🔓 **Lekki 27B Uncensored (MLX)** | 256k | ~15 GB | Nie | Natywny MLX + `Qwen3.8-27B-DFlash2`. |
| 18 | **`UI-Venus-1.5-30B-A3B-qx86-hi-mlx`** | 🎨 **UI / UX Vision** | 256k | ~30 GB | **Tak** | Analiza makiet, interfejsów i design-to-code (`54.7 tok/s`). |
| 19 | **`offstage-macos-cua-v2-8b-mlx-8bit`** | 🖥️ **macOS GUI CUA v2** | 32k | ~9.26 GB | **Tak** | Visual grounding dla aplikacji macOS (`61.6 tok/s`). |
| 20 | **`Unlimited-OCR-2-8bit`** | 🧾 **Faktury / PDF OCR v2** | 128k | ~3.72 GB | **Tak** | Wielostronicowy OCR z bounding-boxami `<PAGE><BLOCK>` (**`170.1 tok/s`**). |
| 21 | **`GLM-OCR-8bit`** | ⚡ **Ultra-Fast OCR 1.1B** | 128k | ~1.51 GB | **Tak** | Najszybszy odczyt tekstu (`"Text Recognition:"`, **`221.1 tok/s`**). |
| 22 | **`granite-docling-v2-2b-mlx`** | 📄 **IBM Docling v2 OCR** | 128k | ~2.85 GB | **Tak** | Konwersja dokumentów do DocLang (`49.9 tok/s`). |
| 23 | **`kev-9b-8bit`** | 🎯 **Decision / Classifier** | 256k | ~8.99 GB | Nie | Kalibrowany klasyfikator `Qwen3.5-9B` (`temp=0.0`, TTFT `0.28s`). |
| 24 | **`DeepSeek-V4-Flash-0731-MXFP4-MLX`** *(`[HDD]`)* | 🗄️ **Deep Reasoning (HDD)** | 256k | ~159 GB | Nie | Złożona logika / architektura (`31–34.6 tok/s` <45k, USB-C HDD). |
| 25 | **`ERNIE-5.5-Flash-Preview`** *(`[HDD]`)* | 🗄️ **Baidu 280B MoE (HDD)** | 256k | ~155.4 GB | Nie | FP4+FP8 + DSpark MTP (`85.1%`, `24.8–35.1 tok/s`, USB-C HDD). |
| 26 | **`Hy4-flash-oQ4h-mtp`** *(`[HDD]`)* | 🗄️ **Tencent Hy4-flash (HDD)** | 256k | ~123.4 GB | **Tak** | Format `oQh` + MTP (`84.9%`, `35.7 tok/s`, USB-C HDD). |
| 27 | **`Inkling-Small-mxfp4`** *(`[HDD]`)* | 🗄️ **Inkling 1 Small (HDD)** | 256k | ~130.6 GB | **Tak** | 256 eksp. MoE VLM (`40.2 tok/s`, USB-C HDD). |
| 28 | **`MiniMax-M3-ConfigI-MLX`** *(`[HDD]`)* | 🗄️ **MiniMax M3 VL (HDD)** | 128k | ~156 GB | **Tak** | Sparse MoE VLM (`25.1 tok/s`, USB-C HDD). |
| 29 | **`flint-v1.1-MLX-8bit`** *(`[HDD]`)* | 🗄️ **Flint v1.1 40B MoE (HDD)** | 256k | ~39.4 GB | Nie | 8-bit 40B MoE (`64.9 tok/s`, USB-C HDD). |
| 30 | **`Laguna-S-2.1-MLX-8bit`** *(`[HDD]`)* | 🗄️ **Laguna MoE (HDD)** | 256k | ~25 GB | Nie | Specjalistyczny coding MoE (USB-C HDD). |

*(Dodatkowo w oMLX / OpenCode jako pozycje 31–32 znajdują się zarchiwizowane `[HDD] Qwen3.8-27B-FP16_huzar_v1` oraz `-SPLASH`.)*

---

## 4. Dobre Praktyki i Zarządzanie Pamięcią (Mac Studio 192 GB)

1. **Watchdog `launchd` (`15s` poll, Single-Model Guard, Heavy-Model RAM Guard `>= 155 GiB` & 7-dniowy SSD Cache Pruner):**
   - W tle działa demon `com.hermes.omlx-single-model-guard` (`~/.hermes/scripts/omlx-single-model-guard.py`, interwał **15s**).
   - **Heavy-Model RAM Guard (`>= 155 GiB`):** Gdy oMLX ładuje giganta (`GLM-5.3-Flash-oQ4e-mtp` ~175–182 GiB, `DeepSeek-V4`, `MiniMax-M3`, `ERNIE-5.5`), watchdog automatycznie wywołuje `POST http://127.0.0.1:8001/v1/memory/release`, zamyka `SplashControl` + `splash-m1` oraz łagodnie zamyka (`SIGTERM`) aplikacje GUI poza allowlistą, a po wyładowaniu giganta sam przywraca `/Applications/Splash.app` w tle.
   - Watchdog pilnuje również konfiguracji `SplashControl` (`port=8001`, `splash-m1`, `allowedHost`, `loop-adapters`) oraz co 6h automatycznie usuwa bloki SSD cache (`~/.omlx/cache`) starsze niż **7 dni**.

2. **Kiedy wybrać Wariant 1, a kiedy Wariant 2?**
   - **Wariant 1 (`./switch-variant.sh 1` – Domyślny / Zero-Swap):** Kompresję wykonuje aktualny model sesji (`provider: auto`). 100% pamięci (186 GB sufitu Metal) zostaje dla aktywnego modelu — obowiązkowy przy gigantach >150 GB (`GLM-5.3`, `DeepSeek-V4`, `MiniMax-M3`, `ERNIE-5.5`).
   - **Wariant 2 (`./switch-variant.sh 2` – Dual-Model Resident):** Obok modelu głównego (do ~130 GB, np. `Qwen4` lub `Flash-Next-oQ5e`) na stałe rezyduje szybki kompresor `Qwen3.8-27B-Uncensored-MLX-SPLASH` (~`15 GB`, `is_pinned: true`, `80.5–118.0 tok/s`).

3. **Praca na lokalnym oknie `1 048 576` (1M) z rodziną `Qwen4-35B-A3B`:**
   - Tylko **10 z 40 warstw** używa KVCache, więc przy kompresji **8-bit TurboQuant KV** pełny 1M kontekstu zajmuje jedynie `~10–12 GiB` KV cache — łącznie **`~70 GB` RAM** dla `Qwen4-35B-A3B-oQ8e-mtp` (ponad 105 GB zapasu!). Pełne szczegóły i benchmarki w **[`Qwen4.md`](Qwen4.md)**.

4. **Hierarchiczne zarządzanie dyskiem (SSD vs Seagate HDD):**
   - Na SSD trzymamy codziennie używane modele (`24` aktywne), a **8 modeli archiwalnych (`~968 GB`)** leży na `/Volumes/Seagate_Expansion_Drive/LLM` z symlinkami i prefiksem `[HDD]`. Nowych kandydatów do przeniesienia sprawdzisz przez `./move_from_SSD_to_HDD.sh --check`.
