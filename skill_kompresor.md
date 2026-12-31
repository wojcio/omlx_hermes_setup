# Architektura Kompresji Kontekstu: Dynamiczny Zero-Swap & Dual-Model Resident

**Stan na:** 31 Grudnia 2026  
**Platforma:** Mac Studio M2 Ultra (192 GB RAM, Metal limit **186 GB**, `oMLX 0.8.10.dev2`, `Splash M1 1.9.3-m1`, `llama-swap v287`, `Hermes Agent v1.1.2`)  
**Repozytorium:** `omlx_hermes_setup`

---

## 🎯 Cel i Założenia Architektury

Hermes Agent do podsumowywania wcześniejszej rozmowy (Context Compression / Auto-Compaction) korzysta z modułu `auxiliary.compression`.

W środowisku z restrykcyjnym zarządzaniem pamięcią RAM (demon `com.hermes.omlx-single-model-guard` odpytujący oMLX co **15s** + Heavy-Model RAM Guard `>= 155 GiB`) oraz sufitem alokacji Metal (**186 GB RAM**) kluczowe jest wyeliminowanie **Cold Swapu** – sytuacji, w której kompresja kontekstu wymusza załadowanie innego ciężkiego modelu z dysku SSD, wyładowując model aktywny i marnując czas na prefill.

Repozytorium udostępnia dwa warianty kompresji zarządzane przez `./switch-variant.sh [1|2]`:

---

## 🏆 Wariant 1: Dynamiczny Model Sesji (`Zero-Swap Dynamic`, Domyślny)

Wbudowany łańcuch rozwiązywania modeli pomocniczych (`agent.auxiliary_client`) w Hermesie realizuje pełną dynamikę sesji:

1. Gdy `auxiliary.compression.provider: auto` oraz `model: ""`, Hermes automatycznie pobiera **aktualny model oraz providera aktywnej sesji** (`main_runtime`).
2. **Przykłady działania w locie:**
   - Rozmowa z `splash/qwen4-huihui-hermes` (`Developer`, `research`, `ops`, `assistant`) ➔ kompresję wykonuje `splash/qwen4-huihui-hermes` na `:8002` bez żadnego przeładowania!
   - Rozmowa z `omlx/Muse-Glimmer-1.5-30B-oQ6e` (`office`) ➔ kompresję wykonuje równoległy `Muse-Glimmer` w oMLX `:8000` (z `cache_compression: true`).
   - Rozmowa z `splash/nemochonk-nano-95b` (`office-pl`) ➔ kompresję wykonuje `nemochonk-nano-95b` (`splash_128g_med`).
   - Rozmowa z `omlx/GLM-5.3-Flash-oQ4e-mtp` (320B MoE, `174,7 GB`) ➔ kompresję wykonuje ten sam model bez wyładowywania go z RAM!
3. **Zalety:**
   - **0s opóźnienia przełączania modeli (Zero-Swap)** dla wszystkich `30` modeli `omlx`, `13` profili `splash` (`:8002`) i `1` `splash_gui` (`:8001`).
   - Prefill kompresji korzysta z istniejącej w RAM pamięci podręcznej KV aktywnej sesji.
   - 100% zgodność z demonem `com.hermes.omlx-single-model-guard` i sufitem `186 GB` Metal.

### Aktywna Konfiguracja Wariantu 1 (`config.variant1-single-model.yaml`):

```yaml
auxiliary:
  compression:
    provider: auto
    model: ''
    base_url: ''
    api_key: ''
    timeout: 360
```

---

## ⚡ Wariant 2: Dedykowany Szybki Kompresor 27B (`Dual-Model Resident`)

W Wariancie 2 model sesji współpracuje z mniejszym, bardzo szybkim modelem dedykowanym wyłącznie do kompresji:

* **Model główny:** `Qwen3.8-Flash-Next-oQ5e-mtp` lub inny model oMLX o rozmiarze do ~130 GB (nie używać z gigantami `>150 GB`).
* **Kompresor:** `Qwen3.8-27B-Uncensored-MLX-SPLASH` (`~15 GB` w RAM, `is_pinned: true`, silnik **Splash M1 `1.9.3-m1`**).
* **Akceleracja Splash:** Podział GPU/ANE (`share 0.26`) oraz spekulatywny draft DFlash2 (**`80,5 tok/s` śr. / do `118,0 tok/s`**, TTFT `0,25–0,31s`).
* **Ochrona Watchdoga:** Flaga `"is_pinned": true` w `model_settings.json` chroni model Splash przed wyładowaniem obok modelu głównego.

### Konfiguracja Wariantu 2 (`config.variant2-dual-model.yaml`):

```yaml
auxiliary:
  compression:
    provider: omlx
    model: 'Qwen3.8-27B-Uncensored-MLX-SPLASH'
    base_url: 'http://127.0.0.1:8000/v1'
    timeout: 300
```

---

## 🔄 Przełączanie wariantów i synchronizacja profili

```bash
# Wariant 1 (Domyślny, Zero-Swap dla wszystkich 6 profili Hermesa):
./switch-variant.sh 1

# Wariant 2 (Dedykowany szybki kompresor 27B Splash):
./switch-variant.sh 2

# Wyłącznie synchronizacja listy modeli oMLX/Splash do wszystkich profili:
./switch-variant.sh --sync-profiles
```
