# Przewodnik Użytkownika: Jak i Do Czego Używać Hermesa z Modelami oMLX i Splash

Praktyczna instrukcja obsługi agenta **Hermes (`v1.1.0`, schemat `v61`)** współpracującego z lokalnym serwerem **oMLX (`0.8.9`, port `:8000`)** oraz dedykowanym serwerem **Splash M1 (`1.9.2-m1` / `SplashControl v1.41.0`, port `:8001`)** na platformie Apple Silicon (Mac Studio 192 GB Unified Memory, limit GPU Metal podniesiony do **186 GB**). Dokument zawiera ściągawkę komend CLI, opis **4 modeli zarejestrowanych w Splashu** oraz dobór optymalnych modeli z bazy **30 modeli oMLX + 1 `splash/default` w Hermesie (`32` modele w oMLX / OpenCode)** pod kątem 7 ról.

---

## 1. Szybki Start – Podstawowe Komendy Hermesa

### Uruchamianie sesji z wybranym modelem
Domyślnie Hermes startuje z modelem `Qwen3.8-Flash-Next-oQ5e-mtp` (~67.5–97 tok/s, VLM + Lightning MTP), natomiast **liderem całej konfiguracji (4/4 PASS, pełne lokalne okno `1M` w `~70 GB` RAM)** jest rodzina **`Qwen4-35B-A3B`** (`oQ8e-mtp` / `Swift-8bit` / `Huihui-oQ8e` / `Uncensored-oQ4e`) oraz **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** (`1M`, `84–96 tok/s`, `54.6 GB` RAM). Aby uruchomić Hermesa od razu z wybranym modelem, użyj flagi `-m`:

```bash
# 🏆 Start z liderem 1M kontekstu (Qwen4-35B-A3B-oQ8e-mtp: 4/4 PASS, szczyt 156.5 tok/s, 58.8 GB RAM)
hermes -m Qwen4-35B-A3B-oQ8e-mtp

# ⚡ Start z szybkim Qwen 4 o skróconym myśleniu (-56.6% <think>, 1.85x szybciej, 1M VLM)
hermes -m Swift-Qwen4-35B-A3B-MLX-8bit

# 🔁 Start na serwerze Splash (:8001, Qwen 4 Looped T=3 + LoRA qwen4-hermes, 1M VLM)
hermes --provider splash -m default

# 🔥 Start z Mistral 5 Nano 95B/1M (54.6 GB RAM, VLM, PL, 84–96 tok/s)
hermes -m NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp

# Start z domyślnym modelem głównym (Qwen3.8-Flash-Next-oQ5e-mtp)
hermes

# Start z lekkim i błyskawicznym Inkling-2-Mini (16.3 GB RAM, natywny DFlash2: 64.5 tok/s, 3/3 PASS)
hermes -m Inkling-2-Mini-oQ4e-mtp

# Start z flagowym gigantem 320B MoE w 4-bit + DFlash2 (174.7 GB RAM, 33.1–40.8 tok/s)
hermes -m GLM-5.3-Flash-oQ4e-mtp

# Błyskawiczne polecenie z linii komend (external_engine: splash w oMLX, 80.5 śr. / do 118.0 tok/s)
hermes -m Qwen3.8-27B-Uncensored-MLX-SPLASH -z "Przedstaw w 3 punktach podsumowanie kluczowych zalet silnika Splash."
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

### Modele w Splashu (`:8001`, `Splash 1.9.2-m1` + `SplashControl v1.41.0`) — który wybrać?
W `SplashControl` (`~/Library/Application Support/Splash/models/`) masz zarejestrowane **4 warianty `Qwen4-35B-A3B`** (uruchamiane z `qwen4-t3` = 72 efektywne warstwy i opcjonalną LoRA `~/lora/qwen4-hermes` lub `~/lora/qwen4-opencode`). W Hermesie (`--provider splash -m default`), OpenCode (`splash_loop/default`) i Cherry Studio jeden alias **`default`** zawsze kieruje na aktualnie wybrany model:

| Model w Splashu (`:8001`) | Kwantyzacja | Dysk / RAM (Splash) | Wizja (VLM) | Cenzura | Kiedy przełączać? |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(domyślny)* | **4-bit `oQ4e`** | `32.8 GiB` / ~`20 GB` | **Tak** | Uncensored | **Codzienny domyślny w SplashControl** (z `qwen4-t3` + LoRA `qwen4-hermes`) — najlżejszy, szybki (`89.7–150.5 tok/s`), z wizją. |
| **`mlx-community/Qwen4-35B-A3B-oQ8e-mtp`** | **Pełny 8-bit `oQ8e`** | `57.8 GiB` / ~`35 GB` | **Tak** | Oficjalny | **Czyste wagi Alibaby** (zero ingerencji abliteracji) — wybierz do najtrudniejszej logiki, kodowania i recenzji. |
| **`mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | **Pełny 8-bit `oQ8e`** | `57.8 GiB` / ~`35 GB` | **Tak** | Abliterated | **Identyczny technicznie z oficjalnym `oQ8e`** (ten sam rozmiar, kwantyzacja, MTP i VLM), jedyna różnica to brak odmów (abliteracja Huihui-AI, **4/4 PASS** w `T=3`). |
| **`orcarouter/Qwen4-35B-A3B-abliterated-MLX`** *(`43GB`)* | **Mieszany 4/5/6/8-bit** *(nie pełny Q8!)* | `40.1 GiB` / ~`26 GB` | **Nie** (`--language-only`) | Abliterated | Lżejszy o `~18 GiB` od pełnych Q8 i zwięzły, ale **wyłącznie tekst/kod** (bez enkodera obrazów/PDF). |

*(W oMLX `:8000` masz jeszcze piąty wariant Qwen 4 — **`Swift-Qwen4-35B-A3B-MLX-8bit`** `57.4 GiB`, 8-bit VLM o skróconym `<think>`, cenzurowany — nie jest zarejestrowany w Splashu.)*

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

Poniżej znajduje się zestawienie **7 ról użytkowników** wraz z przypisaniem najlepszych modeli spośród **30 modeli oMLX + 1 `splash/default` w Hermesie (`32` w oMLX)**.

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
| **🔥 Duży model 95B/1M (Mistral 5 Nano, świetny PL)** | **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | 95.2B MoE / 6.7B akt. w MXFP4 (`54.6 GB` RAM, `1M`, VLM, MTP `74.6%`): **`84.0–96.1 tok/s`** na `oMLX 0.8.8/0.8.9`, TTFT `0.02–0.33s`. |
| **✨ Gęsty 30B/1M (Meta Dense + DFlash2)** | **`Muse-Glimmer-1.5-30B-oQ6e`** | Gęsty 30B 6-bit iMatrix (`29.24 GB` RAM z DFlash2): **`60.0–63.6 tok/s`** na `oMLX 0.8.9` (`2.73×` przyspieszenie). |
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
| **🏆 Szybki asystent 1M bez długiego czekania** | **`Swift-Qwen4-35B-A3B-MLX-8bit`** / **`splash/default` (`Looped T=3`)** | Krótkie, konkretne rozumowanie (`Swift` `-56.6%` `<think>`) albo tryb `Looped T=3` na `:8001` z LoRA `qwen4-hermes` i dostępem przez Cherry Studio. |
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

## 3. Wielka Ściąga: Katalog Wszystkich 30 Modeli oMLX + 1 Splash w Hermesie (`32` w oMLX)

| # | Nazwa Modelu (`hermes -m ...`) | Kategoria | Okno | RAM | Vision | Kiedy wybierać? |
| :-: | :--- | :--- | :---: | :---: | :---: | :--- |
| S | **`--provider splash -m default`** *(4 modele w Splash `:8001`)* | 🔁 **Splash Looped `T=3`** | **1M** | `20–35 GB` | Zależy od modelu | Uniwersalny alias kierujący na aktywny model w `SplashControl` (`Uncensored-oQ4e`, `oQ8e`, `Huihui-oQ8e` lub `43GB` text-only). |
| 1 | **`Qwen4-35B-A3B-oQ8e-mtp`** | 🏆 **Lider 1M (oficjalny Q8)** | **1M** | ~58.8 GB | **Tak** | Czyste wagi Alibaby 8-bit + `incoai` DFlash2, **4/4 PASS** (`401.4s`, szczyt **`156.5 tok/s`**), `1M` w `~70 GB` RAM. |
| 2 | **`Swift-Qwen4-35B-A3B-MLX-8bit`** | ⚡ **Szybki 8-bit (`-54%` think)** | **1M** | ~57.6 GB | **Tak** | Post-training UkisAI eliminujący overthinking (`1.85×` szybciej w kodowaniu, **`185.0 tok/s`** na JSON). |
| 3 | **`Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp`** | 🔓 **Pełny 8-bit Abliterated** | **1M** | ~58.6 GB | **Tak** | Technicznie bliźniaczy do oficjalnego `oQ8e` (VLM + MTP), ale bez odmów (`147.2 tok/s`, TTFT `0.23s`). |
| 4 | **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** | 🔓 **Rekord `178 tok/s` (4-bit)** | **1M** | ~34.0 GB | **Tak** | Najlżejszy Qwen 4 z wizją, **3/3 PASS** (`141.2s`, `bugfix_fs` `19.9s`), domyślny w SplashControl (`~20 GB`). |
| 5 | **`Qwen4-35B-A3B-abliterated-MLX-43GB`** | 🔓 **Mieszany 4/5/6/8-bit** | **1M** | ~41.7 GB | **Nie** | Zwięzły text-only abliterated (**3/3 PASS** w `140.1s`, tylko `11` tur, bez wizji). |
| 6 | **`NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`** | 🔥 **Mistral 5 Nano 95B/1M** | **1M** | ~54.6 GB | **Tak** | MXFP4 + MTP (`74.6%`), **`84.0–96.1 tok/s`** na `oMLX 0.8.8/0.8.9`, świetny PL. |
| 7 | **`NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP`** | 🔓 **Mistral 5 Nano Uncensored** | **1M** | ~63.4 GB | **Tak** | MXFP4 + bezstratne BF16 (dense/attention/Vision/MTP), `30.1–30.6 tok/s`. |
| 8 | **`Muse-Glimmer-1.5-30B-oQ6e`** | ✨ **Meta Dense 30B/1M + DFlash2** | **1M** | ~29.2 GB | **Tak** | 6-bit iMatrix + DFlash2 na `oMLX 0.8.9`: **`60.0–63.6 tok/s`** (`2.73×` szybciej). |
| 9 | **`Qwen3.8-Flash-Next-oQ5e-mtp`** | ⭐ **Domyślny Hermes** | 256k | ~119.9 GB | **Tak** | Sprawdzony balans jakości i prędkości (`oQ5e` + Lightning MTP, `67.5–97 tok/s`). |
| 10 | **`Qwen3.8-Flash-Next-oQ6e-mtp`** | 🧠 **Agent `plan` OpenCode** | 256k | ~141.1 GB | **Tak** | Wyższa 6-bitowa precyzja do planowania architektury (`60.3–100.3 tok/s`). |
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
