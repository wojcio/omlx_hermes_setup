# Konfiguracja Modeli: Hermes Agent, oMLX & Splash

Dokumentacja parametrów kontekstu, okien uwagi oraz parametrów samplingu dla **32 aktywnych modeli w oMLX (`0.8.10.dev2`, build `4731`, `cache.cache_compression: true`)** — odpowiadających **30 modelom `omlx` + 13 profilom `splash` (`llama-swap :8002`) + 1 `splash_gui` (`:8001`) w Hermes Agent (`v1.1.2`, schemat `v61`, 6 profili agentów)** i **32 + 13 + 1 w OpenCode (`v2.6.7`)** — oraz **21 profili w `llama-swap v287` (`*:8002` → `Splash M1 1.9.3-m1 :8001`, `SplashControl v1.42.0`)** na Mac Studio M2 Ultra (192 GB Unified Memory, sufit `186 GB`).

---

## 1. Zestawienie Zbiorcze 32 Aktywnych Modeli w oMLX (`:8000`)

> **Wspólne parametry dla wszystkich modeli:** `min_p: 0.01`, `presence_penalty: 0.00` (ochrona struktur JSON/XML przed ucieczką tokenów) oraz `cache.cache_compression: true` (Lossless Cache Compression `-23%` do `-61%` zapisów SSD). Modele oznaczone `[HDD]` (8 archiwów) są podlinkowane z zewnętrznego dysku `/Volumes/Seagate_Expansion_Drive/LLM`.

| # | Model (Hugging Face) & Architektura | Okno / Wyjście<br>*(Sliding)* | Sampling<br>*(Temp / TopP / TopK / Rep)* | Akceleracja oMLX 0.8.10.dev2 & Przeznaczenie |
| :-: | :--- | :---: | :---: | :--- |
| 1 | [**Qwen4-35B-A3B-oQ8e-mtp**](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ8e-mtp)<br>*(🏆 Qwen 4 MoE VL · 35B/A3B · pełny 8-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Oficjalne czyste wagi Alibaby (`57.8 GiB` dysk, `57.9–58.8 GB` RAM z 23 GB N-gram PLE), 40 warstw (10 KVCache = ~10–12 GiB @1M z 8-bit KV), `activation_fp16_enabled`, **`incoai/Qwen4-35B-A3B-DFlash2`** (**4/4 PASS** w `401.4s`, szczyt **`156.5 tok/s`**); zarejestrowany też w Splash `:8001` |
| 2 | [**Swift-Qwen4-35B-A3B-MLX-8bit**](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-MLX-8bit)<br>*(⚡ UkisAI Swift Qwen 4 · pełny 8-bit · 1M · `-54%` think · VLM)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Post-training redukujący overthinking (`57.4 GiB` dysk, **`57.6 GB` RAM**), `activation_fp16_enabled`, **`incoai/Qwen4-35B-A3B-DFlash2`**: **`1.85×` szybszy** w kodowaniu (`7.34s` vs `13.59s`, `-56.6%` `<think>`) i **`185.0 tok/s`** na JSON-ie faktury (tylko oMLX `:8000`) |
| 3 | [**Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp**](https://huggingface.co/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp)<br>*(🔓 Huihui Abliterated VLM · pełny 8-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Technicznie identyczny z oficjalnym `oQ8e` (`57.8 GiB` dysk, **`58.6 GB` RAM**, te same 389 nadpisań 8-bit, VLM + MTP), jedyna różnica to abliteracja wag przez Huihui-AI (`incoai` DFlash2, TTFT **`0.23s`**, **`147.2 tok/s`**); w Splash `T=3` **4/4 PASS** (`83–101 tok/s`) |
| 4 | [**Qwen4-35B-A3B-Uncensored-oQ4e-mtp**](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp)<br>*(🔓 Qwen 4 MoE VL · Uncensored · 4-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Odcenzurowany Qwen 4 VLM w 4-bit `oQ4e` (`32.8 GiB` dysk, **`34.0 GB` RAM** w oMLX / ~`20 GB` w Splashu), `activation_fp16_enabled`, `incoai` DFlash2: **3/3 PASS** (`141.2s`, `bugfix_fs` **`19.9s`**!), śr. **`105.8`** / rekord **`178.4 tok/s`**; domyślny model startowy SplashControl `:8001` |
| 5 | [**Qwen4-35B-A3B-abliterated-MLX-43GB**](https://huggingface.co/orcarouter/Qwen4-35B-A3B-abliterated-MLX)<br>*(🔓 OrcaRouter Abliterated · mieszany 4/5/6/8-bit · 1M · text-only)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Mieszana kwantyzacja (`base=4-bit`, `484× 8-bit`, `122× 6-bit`, `16× 5-bit`, **`40.1 GiB`** dysk / `41.7 GB` RAM), **bez wizji (`vision=False`)**, `incoai` DFlash2: **3/3 PASS** w **`140.1s`** (najmniej tur: `11`, `81.9–105.6 tok/s`); w Splashu z `--language-only` (`94.4 tok/s`) |
| 6 | [**NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp**](https://huggingface.co/mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp)<br>*(🇵🇱 Mistral 5 Nano · 95B/A7B · MXFP4 · 1M · DFlash2/MTP · VLM)* | **1M** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wspólny model Mistral + NVIDIA (`mistral_large5`, **`54.6 GB` RAM**, VLM, wzorowy PL): `84.0–96.1 tok/s` w oMLX; w `Splash 1.9.3-m1` + `tlwu/DFlash2` (`splash_128g_med`, `medium` + `4096` budget): **`95.3 tok/s` śr.** (`81–137 tok/s`, **4/5 PASS**, profil Hermesa **`office-pl`**) |
| 7 | [**NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP**](https://huggingface.co/pastashrimps/NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP)<br>*(🔓 Mistral 5 Nano · Uncensored · MXFP4+BF16 · 1M · VLM)* | **1M** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Bezstratne BF16 dla dense/attention/`lm_head`/Vision/MTP + MXFP4 dla ekspertów (**`63.4 GB` RAM**): po fixie `#7224` w `oMLX 0.8.10.dev2` przyspieszył o **`+63–83%`** do **`49.0–56.0 tok/s`** (100% JSON), a w `Splash 1.9.3-m1` + `tlwu/DFlash2` osiąga **`74.4 tok/s`** |
| 8 | [**Muse-Glimmer-1.5-30B-oQ6e**](https://huggingface.co/merge-pt/Muse-Glimmer-1.5-30B-oQ6e)<br>*(✨ Meta Dense 30B · 6-bit iMatrix · 1M · Tree DFlash · VLM)* | **1M** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Gęsty 30B VLM (`muse_glimmer`, **`27–29 GB` RAM** z `kaisers/Muse-Glimmer-1.5-30B-DFlash2-MLX-4bit`), Tree DFlash `d15` w `oMLX 0.8.10.dev2`: **`64.1–86.6 tok/s`** (`7.32 tok/cykl`, 100% JSON, `-61%` SSD cache z `cache_compression: true`), równoległy silnik profilu Hermesa **`office`** |
| 9 | [**Qwen3.8-Flash-Next-oQ5e-mtp**](https://huggingface.co/GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp)<br>*(⭐ Domyślny fallback oMLX · Qwen 4 Exp VL · 5-bit · DFlash2)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Format `oQ5e` iMatrix (`vlm`, **`119.1 GB` RAM**), `activation_fp16_enabled`, **`incoai/Qwen3.8-Flash-Next-DFlash2`** (`dflash_enabled: true`, `mtp_enabled: false`): **`60.6–72.6 tok/s`** (`2.59–2.71 tok/cykl`, `3/5 PASS`) |
| 10 | [**Qwen3.8-Flash-Next-oQ6e-mtp**](https://huggingface.co/Jundot/Qwen3.8-Flash-Next-oQ6e-mtp)<br>*(🧠 Agent `plan` OpenCode · Qwen 4 Exp VL · 6-bit · DFlash2)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wyższa 6-bitowa precyzja `oQ6e` iMatrix (`vlm`, **`140.0 GB` RAM**), `activation_fp16_enabled`, **`incoai/Qwen3.8-Flash-Next-DFlash2`**: **`67.2–88.1 tok/s`** (`3.84 tok/cykl`, `3/5 PASS` — o `+10–22.5%` szybszy od `oQ5e`!) |
| 11 | [**GLM-5.3-Flash-oQ4e-mtp**](https://huggingface.co/Jundot/GLM-5.3-Flash-oQ4e-mtp)<br>*(🏛️ Kolos 320B MoE VL · 4-bit · DFlash2)* | **256k** / **32k**<br>*(1M native)* | `0.7` / `0.95` / `20` / `1.05` | 320B MoE (18B akt./tok, **`174.7 GB` RAM** na SSD bez offloadu, chroniony przez Heavy-Model RAM Guard `>= 155 GiB`), VLM, **`incoai/GLM-5.3-Flash-DFlash2`** (`86.6–92.9%` / `3.57–4.29 tok/cykl`), **`33.1–40.8 tok/s`**, TTFT `0.16–0.22s` |
| 12 | [**Inkling-2-Mini-oQ4e-mtp**](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp)<br>*(⚡ Inkling 2 Loop MoE VL · natywny DFlash2)* | **256k** / **32k**<br>*(SW: 1024)* | `1.0` / `0.95` / `-` / `1.05` | Lekki VLM MoE (128 eksp. top-8, pętla `3×`, **`16.3 GB` RAM**), natywny `DFlash2` (`#5808`, `81.1%` / do `5.43 tok/cykl`), **3/3 PASS**, **`64.5 tok/s` śr.** |
| 13 | [**Inkling-2-Mini-oQ4e-mtp-SPLASH**](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp)<br>*(⚡ Inkling 2 Loop MoE VL · `external_engine: splash`)* | **256k** / **32k**<br>*(SW: 1024)* | `1.0` / `0.95` / `-` / `1.05` | Backend **Splash M1** w oMLX + `incoai/Inkling-2-Mini-DFlash2` (**`23.1 GB` RAM**), **3/3 PASS**, śr. **`97.9 tok/s`** (`104.0` w `refactor_tree`, **`100.0 tok/s`** @70.8k) |
| 14 | [**gemma-4-12B-it-oQ8e-mtp**](https://huggingface.co/Jundot/gemma-4-12B-it-oQ8e-mtp)<br>*(🎙️ Gemma 4 Unified · Any-to-Any VLM/Audio)* | **256k** / **32k**<br>*(SW: 512)* | `0.7` / `0.95` / `64` / `1.05` | Tekst + obraz + **audio** (~`13.0 GB` RAM), `activation_fp16_enabled`, TurboQuant KV 8-bit, Lightning MTP (80–92%, do `d8`), **`51.4–68.4 tok/s`** |
| 15 | [**Ternary-Bonsai-2.5-27B-mlx-2bit**](https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit)<br>*(🪶 Prism Hadamard Qwen 3.5 VL · 2-bit)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Ultralekki 2-bit Hadamard 27B VLM (**`8.26 GB` RAM**), TurboQuant KV 8-bit, **`29.7–30.2 tok/s`** |
| 16 | [**Qwen3.8-27B-Uncensored-MLX-SPLASH**](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX)<br>*(⚡ Qwen 3.5 Dense · `external_engine: splash`)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Backend **Splash M1** w oMLX (GPU/ANE split `0.26` + DFlash2, ~`15 GB` RAM), **3/3 PASS**, **`80.5 tok/s` śr.** / **`118.0 tok/s` szczyt**; przypięty kompresor Wariantu 2 |
| 17 | [**Qwen3.8-27B-Uncensored-MLX**](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX)<br>*(🔓 Qwen 3.5 Dense · natywny MLX DFlash2)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Lekki model bez cenzury (~`15 GB` RAM), natywne `Qwen3.8-27B-DFlash2`, TurboQuant KV 8-bit (`skip_last`) |
| 18 | [**UI-Venus-1.5-30B-A3B-qx86-hi-mlx**](https://huggingface.co/nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx)<br>*(🎨 Qwen 3 VL MoE · UI / UX Vision)* | **256k** / **16k**<br>*(Dense)* | `0.7` / `0.80` / `20` / `1.00` | Specjalizowany model UI/UX grounding i screenshot-to-code (~`30 GB` RAM), `vlm`, TurboQuant KV 8-bit (**`54.7 tok/s`**) |
| 19 | [**offstage-macos-cua-v2-8b-mlx-8bit**](https://huggingface.co/exla-ai/offstage-macos-cua-v2-8b-mlx-8bit)<br>*(🖥️ Exla macOS CUA v2 · Qwen3-VL 8B)* | **32k** / **4k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Natywny macOS visual grounding / GUI CUA (`qwen3_vl`, **`9.26 GB` RAM**), ładowanie `2.2s`, **`61.6 tok/s`** |
| 20 | [**Unlimited-OCR-2-8bit**](https://huggingface.co/mlx-community/Unlimited-OCR-2-8bit)<br>*(🧾 Baidu Unlimited-OCR v2 · 8-bit MLX)* | **128k** / **8k**<br>*(DASH)* | `0.0` / `1.00` / `0` / `1.00` | Parsowanie wielostronicowych PDF/faktur z bounding-boxami (`<PAGE><BLOCK>...`, prompt `"Multi page parsing."`), **`3.72 GB` RAM**, TTFT **`0.25s`**, **`170.1 tok/s`** |
| 21 | [**GLM-OCR-8bit**](https://huggingface.co/mlx-community/GLM-OCR-8bit)<br>*(⚡ ZAI GLM-OCR · 1.1B 8-bit MLX)* | **128k** / **8k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Ultralekki, błyskawiczny VLM OCR (`glm_ocr`, prompt `"Text Recognition:"`), **`1.51 GB` RAM**, ładowanie `1.3s`, **`221.1 tok/s`** |
| 22 | [**granite-docling-v2-2b-mlx**](https://huggingface.co/ibm-granite/granite-docling-v2-2b-mlx)<br>*(📄 IBM Granite Docling v2 · 8-bit MLX)* | **128k** / **8k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Oficjalny port MLX IBM do konwersji PDF/skanów na DocLang (tabele, wzory, layout), **`2.85 GB` RAM**, **`49.9 tok/s`** |
| 23 | [**kev-9b-8bit**](https://huggingface.co/mlx-community/kev-9b-8bit)<br>*(🎯 Qwen 3.5-9B Decision/Classifier · 8-bit MLX)* | **256k** / **4k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Skalibrowany model decyzyjny / klasyfikator (`enable_thinking: false`, **`8.99 GB` RAM**), TTFT `0.28s`, prompt eval `222.9 tok/s` |
| 24 | [**[HDD] DeepSeek-V4-Flash-0731-MXFP4-MLX**](https://huggingface.co/TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX)<br>*(🗄️ DeepSeek V4 MoE · Archiwum HDD)* | **256k** / **32k**<br>*(SW: 128)* | `0.6` / `0.95` / `40` / `1.00` | YaRN RoPE (16×), embedded DSpark MTP (depth 3), `fp16` KV (*attention sinks*), `31–34.6 tok/s` (<45k), ~`159 GB` RAM (`HDD`) |
| 25 | [**[HDD] ERNIE-5.5-Flash-Preview**](https://huggingface.co/baidu/ERNIE-5.5-Flash-Preview)<br>*(🗄️ Baidu ERNIE 5.5 MoE · 280B/14B · HDD)* | **256k** / **32k**<br>*(SW: 128)* | `1.0` / `0.95` / `0` / `1.05` | 43 warstwy, 512 eksp. top-10, FP8+MXFP4 (**`155.4 GB` RAM**), `trust_remote_code`, DSpark MTP (`85.1% / 3.08`), `24.8–35.1 tok/s` (`HDD`) |
| 26 | [**[HDD] Hy4-flash-oQ4h-mtp**](https://huggingface.co/Jundot/Hy4-flash-oQ4h-mtp)<br>*(🗄️ Tencent Hy4-flash MoE VL · oQ4h · HDD)* | **256k** / **32k**<br>*(SW: 512)* | `0.9` / `1.00` / `0` / `1.05` | 42 warstwy, 512 eksp. top-16, `oQh` (~`123.4 GB` RAM), VLM, Lightning MTP (`84.9%`, `2.96 tok/cykl`), **`35.7 tok/s`** (`HDD`) |
| 27 | [**[HDD] Inkling-Small-mxfp4**](https://huggingface.co/mlx-community/Inkling-Small-mxfp4)<br>*(🗄️ Inkling 1 Small MoE VL · MXFP4 · HDD)* | **256k** / **32k**<br>*(SW: 512)* | `1.0` / `0.95` / `-` / `1.05` | Thinking Machines Inkling 1 Small (42 warstwy, 256 eksp. top-6, ~`130.6 GB` RAM), VLM, MXFP4, **`40.2 tok/s`** (`HDD`) |
| 28 | [**[HDD] MiniMax-M3-ConfigI-MLX**](https://huggingface.co/thetom-ai/MiniMax-M3-ConfigI-MLX)<br>*(🗄️ MiniMax M3 MoE VL · HDD)* | **128k** / **32k**<br>*(SW: 128)* | `1.0` / `0.95` / `40` / `1.00` | 60 warstw, 128 eksp. top-4, parser `minimax_m3` (`<mm:think>`), ~`156 GB` RAM, `25.1 tok/s` (`HDD`) |
| 29 | [**[HDD] flint-v1.1-MLX-8bit**](https://huggingface.co/lmstudio-community/flint-v1.1-MLX-8bit)<br>*(🗄️ Recursive Flint v1.1 MoE · 8-bit · HDD)* | **256k** / **32k**<br>*(SW: 513)* | `0.6` / `0.95` / `20` / `1.05` | 49 warstw, 256 eksp. top-6, ~`39.4 GiB`, `64.9 tok/s` w `repo` (`HDD`) |
| 30 | [**[HDD] Laguna-S-2.1-MLX-8bit**](https://huggingface.co/Vontra/Laguna-S-2.1-MLX-8bit)<br>*(🗄️ Laguna MoE · 8-bit · HDD)* | **256k** / **32k**<br>*(SW: 512)* | `0.7` / `0.95` / `20` / `1.05` | Parser `laguna`, sliding window 512, Fused MoE, ~`25 GB` RAM (`HDD`) |
| 31 | [**[HDD] Qwen3.8-27B-FP16_huzar_v1**](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1)<br>*(🗄️ Qwen 3.5 Dense FP16 · tylko oMLX/OpenCode · HDD)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wersja FP16 Huzar v1 (~`54 GB`, archiwum `HDD`, poza listą Hermesa) |
| 32 | [**[HDD] Qwen3.8-27B-FP16_huzar_v1-SPLASH**](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1)<br>*(🗄️ `external_engine: splash` · tylko oMLX/OpenCode · HDD)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wariant Splash dla FP16 Huzar (~`54 GB`, archiwum `HDD`, poza listą Hermesa) |

---

## 1.1. Dynamiczny Routing `llama-swap v287` (`*:8002`) → `Splash M1 1.9.3-m1` (`:8001`) + `SplashControl v1.42.0`

Niezależnie od oMLX (`:8000`), na porcie **`*:8002`** (dostępnym lokalnie `127.0.0.1:8002` oraz zdalnie via Tailscale `100.123.37.101:8002`) działa proxy **`llama-swap v287`** (`launchd/com.wojcio.llama-swap.plist`, konfiguracja [`launchd/llama-swap-config.yaml`](launchd/llama-swap-config.yaml) z `-watch-config`, `globalTTL: 900s`). Na żądanie uruchamia ono 1 aktywny proces **`splash-m1 1.9.3-m1`** na stałym porcie **`127.0.0.1:8001`**, dzięki czemu GUI **`SplashControl v1.42.0`** (`autoRecover: false`) automatycznie go adoptuje i wyświetla statystyki live.

**3 makra bazowe w `llama-swap-config.yaml`:**
- `splash_128g`: `--max-memory 128G --max-cache-disk 64G --persistent-cache --idle-release 15m --default-reasoning-effort max --strict-thinking --offline`
- `splash_128g_med`: jw., ale **`--default-reasoning-effort medium --thinking-token-budget 4096`** — dedykowane dla obu `nemochonk-nano-95b*` (eliminuje pętle `<think>`).
- `splash_152g`: `--max-memory 152G` dla ciężkiego `qwen38-flash-next` (`120 GB`).

**21 profili w `llama-swap` (`13` widocznych w Hermesie `providers.splash`, `13` w OpenCode `provider.splash`):**

| Grupa / Profile w `llama-swap` (`:8002`) | Model bazowy + Drafter | LoRA / Loop | Makro / Okno | Uwagi / Prędkość (M2 Ultra) |
| :--- | :--- | :--- | :---: | :--- |
| **`qwen4-huihui-{opencode,hermes}`** *(+ `-loop-*`)* | `Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp` + `incoai/Qwen4-DFlash2` | `qwen4-{opencode,hermes}` (+ `loop-qwen4-t3`) | `splash_128g` · **1M** | **Lider nr 1:** **5/5 PASS** w `63,7 s` (**`147–275 tok/s`**, `74–75%` accept), domyślny dla 4 profili Hermesa. |
| **`qwen4-uncensored-{opencode,hermes}`** *(+ `-loop-*`)* | `dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp` + `incoai/Qwen4-DFlash2` | `qwen4-{opencode,hermes}` (+ `loop-qwen4-t3`) | `splash_128g` · **1M** | Lżejszy 4-bit VLM (`~20–34 GB` RAM, `145+ tok/s`). |
| **`qwen4-official-{opencode,hermes}`** | `mlx-community/Qwen4-35B-A3B-oQ8e-mtp` + `incoai/Qwen4-DFlash2` | `qwen4-{opencode,hermes}` | `splash_128g` · **1M** | Czyste, nieabliterowane wagi Alibaby 8-bit. |
| **`qwen4-swift-{opencode,hermes}`** | `ukisai/Swift-Qwen4-35B-A3B-MLX-8bit` + `incoai/Qwen4-DFlash2` | `qwen4-{opencode,hermes}` | `splash_128g` · **1M** | 8-bit VLM ze skróconym myśleniem (`-54%` `<think>`). |
| **`qwen38-27b-{opencode,hermes}`** | `orcarouter/Qwen3.8-27B-Uncensored-MLX` + `incoai/Qwen3.8-27B-DFlash2` | `qwen38-27b-{opencode,hermes}` | `splash_128g` · 256k | Lekki Dense 27B bez cenzury (`~15 GB` RAM). |
| **`inkling2-mini-{opencode,hermes}`** | `mlx-community/Inkling-2-Mini-oQ4e-mtp` + `incoai/Inkling-2-Mini-DFlash2` | `inkling2-{opencode,hermes}` | `splash_128g` · 256k | Ultralekki VLM MoE (`~16–23 GB` RAM). |
| **`nemochonk-nano-95b`** *(wspólny)* | `mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp` + `tlwu/DFlash2` | — | **`splash_128g_med`** · **1M** | **`95,3 tok/s` śr.** (`81–137 tok/s`, **4/5 PASS**), profil **`office-pl` (`Office.pl`)**. |
| **`nemochonk-nano-95b-uncensored`** *(wspólny)* | `pastashrimps/...-Uncensored-MXFP4-BF16-Vision-MTP` + `tlwu/DFlash2` | — | **`splash_128g_med`** · **1M** | **`74,4 tok/s`** (`1,3–1,5×` szybciej niż `oMLX 0.8.10.dev2`). |
| **`muse-glimmer-1.5`** *(wspólny)* | `merge-pt/Muse-Glimmer-1.5-30B-oQ6e` + `kaisers/DFlash2` | — | `splash_128g` · **1M** | Meta Dense 30B VLM (na co dzień używany równolegle w oMLX dla `office`). |
| **`qwen38-flash-next`** *(wspólny)* | `GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp` + `incoai/Qwen3.8-Flash-Next-DFlash2` | — | **`splash_152g`** · 256k | `120 GB` VLM z nowym drafterem DFlash2. |
| **`ternary-bonsai-27b`** *(wspólny)* | `prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit` | — | `splash_128g` · 256k | Ultralekki 2-bit VLM (`8,3 GB`). |

> **Fallback GUI:** Provider `splash_gui` w Hermesie (`splash_loop` w OpenCode) kieruje bezpośrednio na `http://127.0.0.1:8001/v1` (`default`) na wypadek ręcznego startu modelu w `SplashControl` lub `./run-looped-qwen4.sh`. Ponadto 3 modele w oMLX (`Inkling-2-Mini-oQ4e-mtp-SPLASH`, `Qwen3.8-27B-Uncensored-MLX-SPLASH`, `[HDD] Qwen3.8-27B-FP16_huzar_v1-SPLASH`) używają `external_engine: "splash"`.

---

## 2. Bezpośrednie Linki do Repozytoriów Hugging Face

Wszystkie modele znajdują się w lokalnym katalogu bazowym `~/.lmstudio/models/<Organizacja>/<Nazwa_Modelu>` (modele `[HDD]` są dowiązaniami symbolicznymi do `/Volumes/Seagate_Expansion_Drive/LLM/<Organizacja>/<Nazwa_Modelu>`):

| # | Identyfikator w oMLX / Hermes (`-m`) | Repozytorium Hugging Face | Format / Rozmiar |
| :-: | :--- | :--- | :--- |
| 1 | `Qwen4-35B-A3B-oQ8e-mtp` | [mlx-community/Qwen4-35B-A3B-oQ8e-mtp](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ8e-mtp) | MLX pełny 8-bit `oQ8e` Qwen 4 VLM + `incoai` DFlash2 (`57.8 GiB` · Splash + oMLX) |
| 2 | `Swift-Qwen4-35B-A3B-MLX-8bit` | [ukisai/Swift-Qwen4-35B-A3B-MLX-8bit](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-MLX-8bit) | MLX 8-bit UkisAI Swift Qwen 4 VLM `-54%` think (`57.4 GiB` · oMLX) |
| 3 | `Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp` | [mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp](https://huggingface.co/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp) | MLX pełny 8-bit `oQ8e` Abliterated VLM + `incoai` DFlash2 (`57.8 GiB` · Splash + oMLX) |
| 4 | `Qwen4-35B-A3B-Uncensored-oQ4e-mtp` | [dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp) | MLX 4-bit `oQ4e` Uncensored VLM + `incoai` DFlash2 (`32.8 GiB` · Splash domyślny + oMLX) |
| 5 | `Qwen4-35B-A3B-abliterated-MLX-43GB` | [orcarouter/Qwen4-35B-A3B-abliterated-MLX](https://huggingface.co/orcarouter/Qwen4-35B-A3B-abliterated-MLX) | MLX mieszany 4/5/6/8-bit Abliterated text-only (`40.1 GiB` · Splash + oMLX) |
| 6 | `NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp` | [mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp](https://huggingface.co/mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp) | MLX MXFP4 Mistral 5 Nano 95B VLM + MTP (`54.6 GB` RAM) |
| 7 | `NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP` | [pastashrimps/NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP](https://huggingface.co/pastashrimps/NemoChonk-Nano-95B-A7B-Uncensored-MLX-MXFP4-BF16-Vision-MTP) | MLX MXFP4+BF16 Uncensored Mistral 5 Nano VLM (`63.4 GB` RAM) |
| 8 | `Muse-Glimmer-1.5-30B-oQ6e` | [merge-pt/Muse-Glimmer-1.5-30B-oQ6e](https://huggingface.co/merge-pt/Muse-Glimmer-1.5-30B-oQ6e) | MLX 6-bit iMatrix Meta Dense 30B VLM + DFlash2 (`29.2 GB` RAM) |
| 9 | `Qwen3.8-Flash-Next-oQ5e-mtp` | [GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp](https://huggingface.co/GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp) | MLX `oQ5e` iMatrix MTP (~`119.9 GB` RAM) |
| 10 | `Qwen3.8-Flash-Next-oQ6e-mtp` | [Jundot/Qwen3.8-Flash-Next-oQ6e-mtp](https://huggingface.co/Jundot/Qwen3.8-Flash-Next-oQ6e-mtp) | MLX `oQ6e` iMatrix MTP (~`141.1 GB` RAM) |
| 11 | `GLM-5.3-Flash-oQ4e-mtp` | [Jundot/GLM-5.3-Flash-oQ4e-mtp](https://huggingface.co/Jundot/GLM-5.3-Flash-oQ4e-mtp) | MLX `oQ4e` 320B MoE + `incoai/GLM-5.3-Flash-DFlash2` (`174.7 GB` RAM) |
| 12 | `Inkling-2-Mini-oQ4e-mtp` | [mlx-community/Inkling-2-Mini-oQ4e-mtp](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp) | MLX `oQ4e` Inkling 2 Mini VLM + natywny DFlash2 (`16.3 GB` RAM) |
| 13 | `Inkling-2-Mini-oQ4e-mtp-SPLASH` | [mlx-community/Inkling-2-Mini-oQ4e-mtp](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp) | `external_engine: splash` + `incoai/Inkling-2-Mini-DFlash2` (`23.1 GB` RAM) |
| 14 | `gemma-4-12B-it-oQ8e-mtp` | [Jundot/gemma-4-12B-it-oQ8e-mtp](https://huggingface.co/Jundot/gemma-4-12B-it-oQ8e-mtp) | MLX `oQ8e` Any-to-Any VLM/Audio MTP (`13.0 GB` RAM) |
| 15 | `Ternary-Bonsai-2.5-27B-mlx-2bit` | [prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit](https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit) | MLX 2-bit Hadamard VLM (`8.26 GB` RAM) |
| 16 | `Qwen3.8-27B-Uncensored-MLX-SPLASH` | [orcarouter/Qwen3.8-27B-Uncensored-MLX](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX) | `external_engine: splash` + DFlash2 (~`15 GB` RAM) |
| 17 | `Qwen3.8-27B-Uncensored-MLX` | [orcarouter/Qwen3.8-27B-Uncensored-MLX](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX) | MLX Dense 4-bit + DFlash2 (~`15 GB` RAM) |
| 18 | `UI-Venus-1.5-30B-A3B-qx86-hi-mlx` | [nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx](https://huggingface.co/nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx) | MLX `qx86` UI/UX Vision (~`30 GB` RAM) |
| 19 | `offstage-macos-cua-v2-8b-mlx-8bit` | [exla-ai/offstage-macos-cua-v2-8b-mlx-8bit](https://huggingface.co/exla-ai/offstage-macos-cua-v2-8b-mlx-8bit) | MLX 8-bit Exla macOS CUA v2 Qwen3-VL (`9.26 GB` RAM) |
| 20 | `Unlimited-OCR-2-8bit` | [mlx-community/Unlimited-OCR-2-8bit](https://huggingface.co/mlx-community/Unlimited-OCR-2-8bit) | MLX 8-bit Baidu Unlimited-OCR v2 (`3.72 GB` RAM) |
| 21 | `GLM-OCR-8bit` | [mlx-community/GLM-OCR-8bit](https://huggingface.co/mlx-community/GLM-OCR-8bit) | MLX 8-bit ZAI GLM-OCR 1.1B (`1.51 GB` RAM) |
| 22 | `granite-docling-v2-2b-mlx` | [ibm-granite/granite-docling-v2-2b-mlx](https://huggingface.co/ibm-granite/granite-docling-v2-2b-mlx) | MLX 8-bit IBM Docling v2 VLM (`2.85 GB` RAM) |
| 23 | `kev-9b-8bit` | [mlx-community/kev-9b-8bit](https://huggingface.co/mlx-community/kev-9b-8bit) | MLX 8-bit Qwen3.5-9B Decision/Classifier (`8.99 GB` RAM) |
| 24 | `DeepSeek-V4-Flash-0731-MXFP4-MLX` *(`[HDD]`)* | [TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX](https://huggingface.co/TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX) | MLX MXFP4 MoE (~`159 GB` · USB-C HDD) |
| 25 | `ERNIE-5.5-Flash-Preview` *(`[HDD]`)* | [baidu/ERNIE-5.5-Flash-Preview](https://huggingface.co/baidu/ERNIE-5.5-Flash-Preview) | FP8 + MXFP4 ERNIE 5.5 MoE DSpark (`155.4 GB` · USB-C HDD) |
| 26 | `Hy4-flash-oQ4h-mtp` *(`[HDD]`)* | [Jundot/Hy4-flash-oQ4h-mtp](https://huggingface.co/Jundot/Hy4-flash-oQ4h-mtp) | MLX `oQ4h` Hy4-flash VLM MTP (`123.4 GB` · USB-C HDD) |
| 27 | `Inkling-Small-mxfp4` *(`[HDD]`)* | [mlx-community/Inkling-Small-mxfp4](https://huggingface.co/mlx-community/Inkling-Small-mxfp4) | MLX MXFP4 Inkling 1 Small VLM (`130.6 GB` · USB-C HDD) |
| 28 | `MiniMax-M3-ConfigI-MLX` *(`[HDD]`)* | [thetom-ai/MiniMax-M3-ConfigI-MLX](https://huggingface.co/thetom-ai/MiniMax-M3-ConfigI-MLX) | MLX ConfigI MoE VL (`156 GB` · USB-C HDD) |
| 29 | `flint-v1.1-MLX-8bit` *(`[HDD]`)* | [lmstudio-community/flint-v1.1-MLX-8bit](https://huggingface.co/lmstudio-community/flint-v1.1-MLX-8bit) | MLX 8-bit Flint v1.1 MoE (`39.4 GiB` · USB-C HDD) |
| 30 | `Laguna-S-2.1-MLX-8bit` *(`[HDD]`)* | [Vontra/Laguna-S-2.1-MLX-8bit](https://huggingface.co/Vontra/Laguna-S-2.1-MLX-8bit) | MLX 8-bit Laguna MoE (`25 GB` · USB-C HDD) |
| 31 | `Qwen3.8-27B-FP16_huzar_v1` *(`[HDD]`)* | [orcarouter/Qwen3.8-27B-FP16_huzar_v1](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1) | MLX Dense FP16 (~`54 GB` · USB-C HDD · oMLX/OpenCode) |
| 32 | `Qwen3.8-27B-FP16_huzar_v1-SPLASH` *(`[HDD]`)* | [orcarouter/Qwen3.8-27B-FP16_huzar_v1](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1) | `external_engine: splash` FP16 (~`54 GB` · USB-C HDD · oMLX/OpenCode) |
| *Draft* | `incoai/Qwen4-35B-A3B-DFlash2` | [incoai/Qwen4-35B-A3B-DFlash2](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2) | Długokontekstowy DFlash2 Drafter dla całej rodziny Qwen 4 (`754 MB`) |
| *Draft* | `tlwu/NemoChonk-Nano-95B-A7B-DFlash2` | [tlwu/NemoChonk-Nano-95B-A7B-DFlash2](https://huggingface.co/tlwu/NemoChonk-Nano-95B-A7B-DFlash2) | DFlash2 Drafter dla obu `NemoChonk-Nano-95B` w Splash `1.9.3-m1` (`1.0 GB`, `95.3` / `74.4 tok/s`) |
| *Draft* | `incoai/Qwen3.8-Flash-Next-DFlash2` | [incoai/Qwen3.8-Flash-Next-DFlash2](https://huggingface.co/incoai/Qwen3.8-Flash-Next-DFlash2) | DFlash2 Drafter dla `Qwen3.8-Flash-Next` (`oQ5e`/`oQ6e` w oMLX i `qwen38-flash-next` w `llama-swap`, `1.1 GiB`) |
| *Draft* | `incoai/GLM-5.3-Flash-DFlash2` | [incoai/GLM-5.3-Flash-DFlash2](https://huggingface.co/incoai/GLM-5.3-Flash-DFlash2) | DFlash2 Drafter dla `GLM-5.3-Flash-oQ4e-mtp` (`2.2 GiB` dysk / `+0.78 GB` RAM) |
| *Draft* | `kaisers/Muse-Glimmer-1.5-30B-DFlash2-MLX-4bit` | [kaisers/Muse-Glimmer-1.5-30B-DFlash2-MLX-4bit](https://huggingface.co/kaisers/Muse-Glimmer-1.5-30B-DFlash2-MLX-4bit) | 4-bit DFlash2 Drafter dla `Muse-Glimmer-1.5-30B-oQ6e` (`1.6 GiB`, Tree DFlash `d15`, `64–87 tok/s`) |
| *Draft* | `incoai/Inkling-2-Mini-DFlash2` / `Qwen3.8-27B-DFlash2` | [incoai/Inkling-2-Mini-DFlash2](https://huggingface.co/incoai/Inkling-2-Mini-DFlash2) | Draftery DFlash2 dla `Inkling-2-Mini` i `Qwen3.8-27B` |
| *Loop* | `sliderforthewin/Looped-Qwen4-35B-A3B` | [sliderforthewin/Looped-Qwen4-35B-A3B](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B) | Pure-Recurrence Loop Adapter (`~/lora/loop-qwen4-t3`, `0.35 GB`, Splash) |
| *LoRA* | `qwen4`, `qwen38-27b`, `inkling2` × `{hermes,opencode}` (`~/lora/`) | [harness-hub/Qwen4-35B-A3B-hermes-adapted](https://huggingface.co/harness-hub/Qwen4-35B-A3B-hermes-adapted) | Komplet **6 adapterów PEFT LoRA** z `harness-hub` w `~/lora/` podpiętych pod `llama-swap :8002` |

---

## 3. Warianty Architektury Kompresora w Hermesie

Dostępne są dwa zoptymalizowane warianty konfiguracji:

### 🏆 Wariant 1: Zero-Swap Dynamic (Domyślny & Rekomendowany: Kompresor = Model Sesji)
* **Model główny:** Dowolny z **30 modeli `omlx` + 13 profili `splash` (`:8002`) + 1 `splash_gui` (`:8001`) w Hermesie (`32` w oMLX)** — w codziennej pracy 4 z 6 profili używają **`splash/qwen4-huihui-hermes`**, `office` działa równolegle na **`omlx/Muse-Glimmer-1.5-30B-oQ6e`**, a `office-pl` na **`splash/nemochonk-nano-95b`** (`splash_128g_med`)
* **Kompresor (`auxiliary.compression`):** `provider: auto`, `model: ""`
* **Zasada działania:** Hermes dynamicznie używa do kompresji tego samego modelu, który aktualnie prowadzi konwersację.
* **Zalety:**
  - **0 sekund opóźnienia przełączania modeli (Zero Swap)** – model jest już w RAM i w pamięci podręcznej KV.
  - Pełna dynamika: zmiana modelu w Hermesie automatycznie zmienia model wykonujący kompresję.
  - 100% zgodność z regułą pojedynczego modelu w RAM (`len(loaded) <= 1`, sufit pamięci oMLX `186 GB`, Heavy-Model RAM Guard `>= 155 GiB`).

### ⚡ Wariant 2: Dual-Model Resident (Szybki Dedykowany Kompresor 27B)
* **Model główny:** `Qwen3.8-Flash-Next-oQ5e-mtp` (256k, ~119.9 GB) lub `Qwen4-35B-A3B-oQ8e-mtp` (1M, ~58.8 GB)
* **Kompresor (`auxiliary.compression`):** `Qwen3.8-27B-Uncensored-MLX-SPLASH` (256k, ~15 GB, silnik **Splash M1 `1.9.3-m1`**)
* **Zasada działania:** Dedykowany, mniejszy model 27B realizuje podsumowania kontekstu napędzany ultraszybkim silnikiem Splash M1 z podziałem GPU/ANE (`share 0.26`) oraz akceleracją spekulatywną DFlash2 (`3.5–3.92` tok/cykl).
* **Integracja z Watchdogiem:** Model 27B Splash ma ustawioną flagę `"is_pinned": true` w `model_settings.json`, dzięki czemu demon Watchdoga nie wyładowuje go z pamięci obok modelu głównego.
* **Pamięć RAM:** ~120 GB (`Flash-Next-oQ5e`) + 15 GB (`27B Splash`) + ~1.3 GB (`DFlash2 draft`) = **~136.3 GB** (dla `Qwen4-35B-A3B-oQ8e-mtp` zaledwie **~75 GB**, zostawiając ponad 100 GB zapasu pod limitem `186 GB`).
* **Zalety:** Błyskawiczny prefill, generowanie **`80.5 tok/s` śr.** (do **`118.0 tok/s`**), minimalny TTFT **0.25–0.31s** i zerowe obciążenie głównego modelu podczas kompresji.
* **Ograniczenie:** Wariant 2 nie powinien być używany z gigantami >150 GB (`GLM-5.3-Flash-oQ4e-mtp` 174.7 GB, `ERNIE-5.5-Flash-Preview` 155.4 GB, `DeepSeek-V4-Flash MXFP4` 159 GB, `MiniMax-M3` 156 GB), dla których należy aktywować Wariant 1 (Zero-Swap).

---

## 4. Przełączanie Wariantów (`switch-variant.sh`)

W katalogu projektu znajduje się skrypt umożliwiający błyskawiczną zmianę aktywnego wariantu:

```bash
# Aktywacja Wariantu 1 (Domyślny):
./switch-variant.sh 1

# Aktywacja Wariantu 2 (Dual-Model 27B):
./switch-variant.sh 2
```

Skrypt automatycznie:
1. Podmienia pliki `config.yaml` oraz `model_settings.json`.
2. Kopiuje je do aktywnych katalogów systemowych `~/.hermes/` oraz `~/.omlx/`.

---

## 5. Timeouty i Rozwiązanie Problemu "Nieaktywnego Modelu"

W logach Hermesa zidentyfikowano problem, w którym przy długim kontekście (~175k tokenów) proces kompresji był przerywany komunikatem:
```text
WARNING run_agent: Context compression made no progress for 120.0s; continuing without compression
```
**Przyczyny i zastosowane poprawki:**
1. **Zwiększenie `context_timeout_seconds` do 300s:** Faza prefillu dla 175k tokenów na modelu 122B trwa 1.5–3 minuty. Zwiększenie timeoutu do 5 minut gwarantuje, że Hermes nie uzna modelu za zawieszony w trakcie prefillu.
2. **`context_total_ceiling_seconds: 1200`:** Łączny bezpieczny czas na całą procedurę kompresji to 20 minut.
3. **Odblokowanie pełnego 256k okna:** Usunięto błąd, w którym Hermes odrzucał model kompresora poniżej progu 64k.
4. **Wymuszenie lokalnego oMLX:** Skierowano `auxiliary.compression.provider: omlx` zamiast `auto`, co wyeliminowało błędy braku kredytów (402) i przekroczenia okna (400) w OpenRouterze.

### 5.1. Obserwacja Produkcyjna: Skalowanie Prędkości `DeepSeek-V4-Flash-0731-MXFP4-MLX` w Funkcji Kontekstu

Analiza telemetrii `server.log` (porównanie `oMLX 0.7.2` oraz `oMLX 0.7.3.dev2`) wykazała silną zależność prędkości generowania (`TG tok/s`) od bieżącej długości promptu w sesji:

| Wersja oMLX | Długość kontekstu (`prompt`) | Czas kroku (`backbone / cykl`) | Akceptacja DSpark MTP (`tok/cykl`) | Prędkość generowania (`TG tok/s`) |
| :--- | ---: | ---: | ---: | ---: |
| `0.7.2` | **9 623 – 41 708** | `92.1 – 102.3 ms` | `3.30 – 3.65` (89–96%) | **31.0 – 34.6 tok/s** |
| `0.7.2` | **63 578** | `101.2 ms` | `3.03` (85.2%) | **28.3 tok/s** |
| `0.7.3.dev2` | **66 709** | **`95.0 ms`** | **`3.01` (92.5%)** | **30.0 tok/s** |
| `0.7.3.dev2` | **161 154** | `115.0 ms` | `2.98` (84.3%) | **24.7 tok/s** |
| `0.7.2` | **213 534 – 225 841** | `121.8 – 132.1 ms` | `2.58 – 2.76` (80–83%) | **20.9 – 21.7 tok/s** |
| `0.7.3.dev2` | **226 775 – 232 273** | `125.2 – 127.6 ms` | `2.88 – 3.10` (81–88%) | **21.5 – 23.7 tok/s** |

**Kluczowe wnioski techniczne z logów oMLX:**
1. **Brak regresji po aktualizacji do `0.7.3.dev2`:** Przy porównywalnym kontekście (`~65k` oraz `~226k` tokenów) wersja `0.7.3.dev2` utrzymuje o `~1–1.5 tok/s` wyższą przepustowość niż `0.7.2`, a natychmiast po kompresji kontekstu z `232k` do `66k` prędkość wraca w okolice **30+ tok/s**.
2. **Automatyczne wyłączenie TurboQuant KV przez *attention sinks*:** Pomimo ustawienia `turboquant_kv_enabled: true` w konfiguracji, podczas ładowania modelu scheduler oMLX loguje: `TurboQuant disabled: model uses attention sinks, which are not supported by TurboQuant's quantized attention kernels; keeping fp16 KV cache`. Przy wadze modelu `158.84 GB` w RAM i kontekście powyżej `225k` tokenów aktywuje się próg *Soft memory pressure* (`current=164.3GB, soft=164.1GB`), a koszt przeszukiwania bufora przez kernel `DSV4F/M2 v25 MMA indexer score` wydłuża krok `backbone` z `~95 ms` do `~128 ms` (+35%).
3. **Dynamika akceptacji wbudowanego draftera `embedded DSpark` (3 stages, width 3):** Na krótkim kontekście drafter osiąga 91–96% akceptacji (`3.5 tok/cykl`), natomiast przy głębokim kontekście (>210k) i generowaniu rozbudowanych argumentów JSON dla narzędzi (`finish_reason=tool_calls`) akceptacja spada do 80–84% (`2.6–2.9 tok/cykl`), co w połączeniu z dłuższym krokiem `backbone` daje wynikowe **~21–24 tok/s**.

### 5.2. Benchmark 7 Nowych Modeli MLX/MTP (Listopad 2026, oMLX 0.7.4.dev1, Limit 186 GB RAM)

Wyniki pomiarów przeprowadzonych na Mac Studio M2 Ultra (192 GB Unified Memory, `iogpu.wired_limit_mb=186777`, `memory_guard_custom_ceiling_gb: 186.0`):

| Model | Architektura | RAM w oMLX | TTFT (Hot) | Prędkość Decode (`tok/s`) | Akceleracja MTP / FP16 Recast |
| :--- | :--- | ---: | ---: | ---: | :--- |
| **`Qwen3.8-Flash-Next-oQ5e-mtp`** *(ref)* | `qwen4_exp` (VLM) | `119.90 GB` | `0.58s` | **67.52 – 72.98 tok/s** | `activation_fp16_enabled: true`, MTP 65.6–79.8% (`2.24 tok/cykl`) |
| **`Qwen3.8-Flash-Next-oQ6e-mtp`** | `qwen4_exp` (VLM, 6-bit) | `141.08 GB` | `0.58s` | **60.62 – 63.92 tok/s** | `activation_fp16_enabled: true`, MTP 60.9–69.7% (`2.59 tok/cykl`) |
| **`GLM-5.3-Flash-oQ4e-mtp`** | `glm5_next` (320B/A18B VLM) | `173.86 GB` | **`0.17s`** *(bf16)* | **25.85 – 29.89 tok/s** | 100% w RAM, Fused KDA prework, MTP 82.5% (`3.00 tok/cykl`) |
| **`GLM-5.3-Flash-oQ2e-mtp`** | `glm5_next` (320B/A18B VLM) | `102.87 GB` | `0.81s` | **32.05 – 37.63 tok/s** | Hybrydowy 2-bit/4-bit (-71 GB RAM!), Fused KDA, MTP 71.5–77.3% (`2.39 tok/cykl`) |
| **`gemma-4-12B-it-oQ8e-mtp`** | `gemma4_unified` (VLM/Audio) | `13.01 GB` | `0.60s` | **51.38 – 68.38 tok/s** | `activation_fp16_enabled: true`, MTP 80.3–92.4% (`3.34 tok/cykl`, depth `d8`) |
| **`gemma-4-31B-it-oQ6e-mtp`** | `gemma4` (Dense 31B VLM) | `26.25 GB` | `0.93s` | **32.41 – 34.03 tok/s** | `activation_fp16_enabled: true` (+42% speedup), `gemma4_verify_kernel`, MTP 88.4% (`4.38 tok/cykl`) |
| **`Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed`** | `prism_hadamard_qwen35` (VLM) | **`8.23 GB`** | `0.77s` | **31.41 tok/s** | 2-bit Hadamard, automatyczne zwolnienie 420 MB biasów t5, KV 8-bit |
| **`Nanbeige4.3-33B-MLX-6bit`** | `llama` (Dense 33B, **512k**) | `25.23 GB` | `0.93s` | **19.42 – 19.58 tok/s** | Okno kontekstu **524 288 tokenów (512k)**, KV 8-bit (`skip_last`) |

### 5.3. Porównanie A/B `GLM-5.3-Flash-oQ2e-mtp` vs `GLM-5.3-Flash-oQ4e-mtp` (13 Listopada 2026)

Bezpośrednie testy porównawcze na Mac Studio M2 Ultra (192 GB RAM, czyste wywołania API oMLX w trybie domyślnym `Max` z pełnym czyszczeniem RAM między modelami):

* **Architektura kwantów (`README.md` / `oq_imatrix_report.json`):** W obu checkpointach warstwy krytyczne (`8.976B` wag Affine 8-bit, `0.607B` BF16, `0.086B` FP32, Vision Encoder `1.050 GiB`, głowica MTP `4.013 GiB`) oraz kalibracja imatrix (`oqe_code_multilingual`, 100% pokrycia `38 688` ekspertów) są identyczne. Różni się wyłącznie `304.406B` wag routowanych ekspertów MoE (Affine 2-bit `2.746 bpw` w `oQ2e` vs Affine 4-bit `4.641 bpw` z nowszym „Better Low-Bit oQ” `#4776` w `oQ4e`).
* **Pamięć i szybkość:**
  * `oQ2e-mtp`: `102.87 GB` w RAM (`107.86 GB` estymacja), cold-load **18.87 s**, generacja **30.4–35.1 tok/s**.
  * `oQ4e-mtp`: `173.73 GB` w RAM (`182.28 GB` estymacja pod limitem `186 GB`), cold-load **177.07 s**, generacja **25.0–30.0 tok/s**, wyraźnie głębsze trafienia MTP (`d3 = 968/1285` vs `414/546` w zadaniu kombinatorycznym).
* **Jakość rozumowania i wnioski konfiguracyjne:**
  * **Tool-calling na czystym prompcie:** oba modele zdały w ~5.4–5.6 s (`oQ4e` w 37 tok, `oQ2e` w 67 tok).
  * **Wielowarunkowa logika / bug-hunt / kombinatoryka:** `oQ4e` rozwiązał zagadkę z 5 warunkami bezbłędnie (wyłapując dodatkowo dwuznaczność sformułowania) oraz użył zwięzłego dowodu bijekcją, podczas gdy `oQ2e` pogubił warunek w zagadce logicznej i częściej wpadał w rozwlekłe wyliczanie ręczne lub pętle powtórzeń w długim `<think>`.
  * **Korekta ustawień (historyczna) i decyzja końcowa (13 Listopada 2026):** mimo podniesienia okna `oQ2e-mtp` do `524 288` i `temperature: 1.0`, w wieloturowym benchmarku OpenCode (`omlx_bench.sh`) `GLM-5.3-Flash-oQ2e-mtp` przegrał zdecydowanie z lżejszym i ponad 2x szybszym `Qwen3.8-Flash-Next-oQ5e-mtp` (oraz `oQ4e-mtp`), dlatego **`GLM-5.3-Flash-oQ2e-mtp` został trwale usunięty** z dysku SSD (~103 GiB odzyskane) i konfiguracji (`24` modele w Hermesie / `26` w oMLX). **`GLM-5.3-Flash-oQ4e-mtp`** pozostaje przy `262 144` (256k) i `temperature: 0.7`.
  * **Pułapka `chat_template.jinja`:** szablon modelu rozpoznaje wyłącznie `low` i `high` — każde inne ustawienie (w tym `effort: medium` z Hermesa) aktywuje tryb **`Max`**.

### 5.4. Benchmark OpenCode (`omlx_bench.sh`) & Splash `1.6.1-m1` (13 Listopada 2026)

* **Zautomatyzowany benchmark [`./omlx_bench.sh`](omlx_bench.sh):** testuje wszystkie aktywne modele z SSD (pomijając `[HDD]`) tym samym wieloturowym zapytaniem narzędziowym OpenCode (`describe the repo in this directory`).
* **`Splash 1.6.1-m1` (`Qwen3.8-27B-Uncensored-MLX-SPLASH`):** po aktualizacji silnika do **`1.6.1-m1`** model zaliczył pełny bieg OpenCode (`PASS w 197.2s | tury=4 tools=6(rep=0) max_prompt=28792 avg_tps=69.2 odp=3601 zn.`, szczyt **91.2 tok/s** w 2. turze).
* **Archiwizacja `Qwen3.8-27B-FP16_huzar_v1-SPLASH` (`[HDD]`):** oznaczony jako `[HDD]` w `model_settings*.json` oraz OpenCode.
* **Naprawa `MiniMax-M3-ConfigI-MLX` > 4096 tokenów w oMLX `0.8.0` (`jundot/omlx#5233` / PR `#5239`):** po aktualizacji do oMLX `0.8.0` (build `3789`) kernel automatycznie wykrywa limit threadgroup M2 Ultra i przełącza prefill na `masked sparse path` — re-test w `omlx_bench.sh` przeszedł czysto (**PASS**, `max_prompt=16376`, `25.1 tok/s` decode, `155.6 GB` RAM, bez błędów Metal; zimny prefill 15.4k trwa `211.7s`, kolejna tura z cache `20.5s`). Przeniesiony na HDD z uwagi na obecność szybszych alternatyw (`GLM-5.3-Flash`, `DeepSeek-V4-Flash MXFP4`).

### 5.5. Pełny Benchmark 19 Modeli SSD w `omlx_bench.sh`, oMLX 0.8.3 & Splash 1.7.0-m1.1 (23 Listopada 2026)

Test automatyczny [`./omlx_bench.sh`](omlx_bench.sh) w OpenCode (`describe the repo in this directory`, `--variant high --timeout 600`) na Mac Studio M2 Ultra (192 GB RAM, `iogpu.wired_limit_mb=186777`, oMLX 0.8.3, Splash 1.7.0-m1.1 z hotfixem `#75`):

#### 📊 Tabela Zbiorcza Wyników (19/19 PASS, 0 błędów, 0 powtórzeń narzędzi):

| # | Model | Status | Czas | Tury | Tools (powt.) | Max prompt | Avg tok/s | MTP accept (tok/cykl) | RAM freed | Długość odp. |
|---:|:---|:---:|---:|---:|---:|---:|---:|:---:|---:|---:|
| 1 | `Qwen3.8-Flash-Next-oQ5e-mtp` | **PASS** | 122.5s | 4 | 5 (0) | 28 504 | 61.0 | 81.3% (2.09) | 120.89 GB | 3482 zn. |
| 2 | `Qwen3.8-Flash-Next-oQ6e-mtp` | **PASS** | 129.1s | 5 | 6 (0) | 27 622 | 64.2 | 81.4% (2.85) | 142.42 GB | 2842 zn. |
| 3 | `Qwen3.8-Flash-Next-MTPLX-Optimized-Speed` | **PASS** | 143.3s | 8 | 11 (0) | 33 881 | 43.7 | - | - | 3992 zn. |
| 4 | `GLM-5.3-Flash-oQ4e-mtp` | **PASS** | 491.2s | 3 | 4 (0) | 24 245 | 22.6 | 82.3% (2.86) | 173.79 GB | 2384 zn. |
| 5 | `Hy4-flash-oQ4h-mtp` *(re-test v0.8.3)* | **PASS** | **181.7s** | 7 | 6 (0) | 24 818 | **35.7** | **84.9% (2.96)** | 123.38 GB | **3505 zn.** |
| 6 | `Inkling-2-Mini-oQ4e-mtp` *(re-test v0.8.3)*| **PASS** | **112.4s** | 5 | 5 (0) | 30 279 | **41.2** | **71.1% (2.11)** | **15.65 GB** | **3545 zn.** |
| 7 | `Inkling-Small-mxfp4` | **PASS** | **124.4s** | 4 | 3 (0) | 17 489 | **40.2** | - | 130.64 GB | 1355 zn. |
| 8 | `gemma-4-12B-it-oQ8e-mtp` | **PASS** | 59.7s | 2 | 1 (0) | 17 156 | 35.8 | 77.4% (2.92) | 12.70 GB | 2636 zn. |
| 9 | `gemma-4-31B-it-oQ6e-mtp` | **PASS** | 187.5s | 3 | 2 (0) | 21 468 | 24.2 | 78.9% (3.90) | 26.08 GB | 2421 zn. |
| 10 | `Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed` | **PASS** | 373.8s | 6 | 11 (0) | 38 691 | 27.8 | - | 8.01 GB | 4466 zn. |
| 11 | `Nanbeige4.3-33B-MLX-6bit` | **PASS** | 459.8s | 5 | 8 (0) | 31 723 | 15.8 | - | 25.06 GB | 3838 zn. |
| 12 | `Qwen3.8-27B-Uncensored-MLX` | **PASS** | 292.0s | 4 | 6 (0) | 30 825 | 30.3 | 74.8% (3.31) | 17.76 GB | 3673 zn. |
| 13 | `DeepSeek-V4-Flash-0731-MXFP4-MLX` | **PASS** | 227.2s | 5 | 11 (0) | 34 989 | 32.5 | 89.1% (3.10) | 155.59 GB | 3601 zn. |
| 14 | `Laguna-S-2.1-MLX-8bit` | **PASS** | 219.7s | 6 | 14 (0) | 54 340 | 34.8 | - | 116.33 GB | 136 zn. |
| 15 | `Ornith-1.5-35B-A3B-Abliterated-MLX-BF16` | **PASS** | 70.9s | 4 | 7 (0) | 28 063 | 52.0 | - | 64.56 GB | 2765 zn. |
| 16 | `Qwen3.8-27B-Uncensored-MLX-SPLASH` | **PASS** | 266.3s | 4 | 5 (0) | 24 144 | **72.9** | - | - | 3283 zn. |
| 17 | `UI-Venus-1.5-30B-A3B-qx86-hi-mlx` | **PASS** | 29.7s | 1 | 0 (0) | 15 815 | 54.7 | - | 25.70 GB | 1822 zn. |
| 18 | `Qwen3.8-27B-Coder390-...-MTP-DFlash2` | **PASS** | 246.3s | 5 | 6 (0) | 32 837 | 28.1 | 86.8% (3.42) | 30.05 GB | 3430 zn. |
| 19 | `flint-oQ8e` | **PASS** | 92.4s | 4 | 7 (0) | 29 479 | 60.6 | - | 39.37 GB | 4157 zn. |

#### 🔍 Szczegółowe Wnioski i Charakterystyka Nowych Modeli:

1. **`Inkling-Small-mxfp4` (Thinking Machines Inkling 1 Small MoE VLM):**
   - **Specyfikacja:** 42 warstwy, 256 ekspertów (top-6 aktywnych), format `mxfp4`, pamięć **130.6 GB RAM**.
   - **Wydajność w OpenCode:** Wynik **PASS w 124.4s**, stała prędkość decode **40.2 tok/s**, zerowa redundancja narzędzi (`tools=3, rep=0`), prompt `17.5k`.
   - **Charakterystyka:** Bardzo spójny, precyzyjny model programistyczno-architektoniczny o wysokiej kulturze kodu i natywnym wsparciu VLM.

2. **`Inkling-2-Mini-oQ4e-mtp` (Thinking Machines Inkling 2 Mini MoE VLM):**
   - **Specyfikacja:** 128 ekspertów (top-8), pętla `3× pass`, bundled DSpark (`block=8, depth=7`), zaledwie **15.65 GB RAM**.
   - **Skok wydajności w oMLX 0.8.3:** Skrócenie czasu z `160.8s` do **`112.4s` (-30%)** oraz wzrost szybkości z `32.2 tok/s` do **`41.2 tok/s` (+28%)**.
   - **Jakość odpowiedzi:** Generuje wybitnie szczegółowe, tabelaryczne opisy projektów (`3545 zn.`), działając bezbłędnie wieloturowo w pętli agenta.

3. **`Hy4-flash-oQ4h-mtp` (Tencent Hy4-flash MoE VLM):**
   - **Specyfikacja:** 42 warstwy, 512 ekspertów (top-16 aktywnych), innowacyjny format kwantyzacji `oQh` (Rotated Codes, `123.38 GB RAM`), Engram FP8, Lightning MTP.
   - **Krytyczne poprawki w oMLX 0.8.3:** Fix `#5534` (utrzymanie historii tur po cache hit) oraz `#5476` (brak wycieku `<think>` do odpowiedzi) rozwiązały wcześniejsze problemy z pętlami.
   - **Wydajność:** Skok jakości z 3/10 do **10/10** — czysty **PASS w 181.7s**, **35.7 tok/s** decode, rewelacyjna akceptacja MTP **84.9% (`2.96 tok/cykl`)**, precyzyjna analiza kodu (`3505 zn.`).

4. **Liderzy Przepustowości Decode (Listopad 2026 — archiwalne przed Qwen 4):**
   - **Splash M1:** `Qwen3.8-27B-Uncensored-MLX-SPLASH` osiąga **72.9 tok/s** na silniku Splash 1.7.0-m1.1.
   - **Rodzina Qwen 3.8 Flash Next:** `oQ6e-mtp` (**64.2 tok/s**), `oQ5e-mtp` (**61.0 tok/s**).
   - **Lekkie MoE:** `flint-oQ8e` (**60.6 tok/s**), `UI-Venus-1.5-30B` (**54.7 tok/s**), `Ornith-1.5-35B` (**52.0 tok/s**).

---

### 5.6. Wieloetapowy Benchmark (`omlx_bench.sh --stages all`) & Nowy Lider `Qwen4-35B-A3B-oQ8e-mtp` z Oknem 1M (Grudzień 2026)

Od 29 Listopada 2026 skrypt [`./omlx_bench.sh`](omlx_bench.sh) został rozszerzony o tryb wieloetapowy (`--stages repo,refactor_tree,bugfix_fs,bugfix_dpll` / `--stages all`) z 3 deterministycznymi, pure-stdlib zadaniami programistycznymi z Hugging Face [`nuprl/CanItEdit`](https://huggingface.co/datasets/nuprl/CanItEdit) weryfikowanymi ukrytymi testami jednostkowymi (`bench_tasks/canitedit/`). Wszystkie przebiegi wykonano na Mac Studio M2 Ultra (192 GB RAM, sufit `186 GB`, `oMLX 0.8.5` / `0.8.5rc2`, `Splash 1.7.4-m1` / `1.7.5-m1`, `--variant high`, `--timeout 300`).

#### 🏆 Tabela Zbiorcza Wyników Grudniowych (`CanItEdit` + `repo`):

| Model | Silnik / Akceleracja | RAM | Wynik | `repo` | `refactor_tree` | `bugfix_fs` | `bugfix_dpll` *(SAT)* | Śr. / Szczyt `tok/s` |
| :--- | :--- | ---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 🏆 **`Qwen4-35B-A3B-oQ8e-mtp`** *(Lider **1M** · `DFlash2`)* | `oMLX 0.8.6rc1` + `DFlash2` + FP16 | `57.2 GB` | **4/4 PASS** (`401.4s`) | **PASS** `35.9s`<br>`77.9 tok/s` | **PASS** `41.8s`<br>**`116.1 tok/s`** | **PASS** `25.5s`<br>**`102.3 tok/s`** | **PASS** `292.1s`<br>**`91.5 tok/s`** @44.3k | **`99.0`** / **`138.7`**<br>*(`2.83 tok/cykl`)* |
| 🏆 **`Qwen4-35B-A3B-oQ8e-mtp`** *(baseline `0.8.5` MTP)* | `oMLX 0.8.5` + Lightning MTP + FP16 | `57.9 GB` | **4/4 PASS** (`406.1s`) | **PASS** `48.5s`<br>`76.4 tok/s` | **PASS** `36.7s`<br>**`125.0 tok/s`** | **PASS** `53.2s`<br>**`97.3 tok/s`** | **PASS** `262.1s`<br>**`100.8 tok/s`** @47k | **`103.4`** / **`147.8`** *(E2E **`153.9`**)* |
| 🔓 **`Qwen4-35B-A3B-Uncensored-oQ4e-mtp`** *(Rekord `tok/s`, **1M**)* | `oMLX 0.8.6rc1` + `DFlash2` + FP16 | **`34.0 GB`** | **3/3 PASS** (`141.2s`) | **PASS** `57.8s`<br>`76.4 tok/s` | **PASS** `49.9s`<br>**`128.1 tok/s`** | **PASS** **`19.9s`**<br>`101.6 tok/s` | *(nie test. w serii)* | **`105.8`** / **`178.4`**<br>*(`2.88` / `3.60`)* |
| 🔓 **`Qwen4-35B-A3B-abliterated-MLX-43GB`** *(OrcaRouter 5/6/8-bit, **1M**)* | `oMLX 0.8.6rc1` + `DFlash2` + FP16 | `41.7 GB` | **3/3 PASS** (**`140.1s`**) | **PASS** `58.4s`<br>`68.4 tok/s` | **PASS** **`43.1s`**<br>`91.0 tok/s` *(4 tury!)* | **PASS** `25.0s`<br>`83.0 tok/s` | *(nie test. w serii)* | `81.9` / **`105.6`**<br>*(`2.37 tok/cykl`)* |
| 🔓 **`Qwen4-35B-A3B-abliterated-MLX-34GB`** *(usunięty 8.12 po teście)* | `oMLX 0.8.6rc1` + `DFlash2` + FP16 | **`33.1 GB`** | **3/3 PASS** (`145.3s`) | **PASS** `58.0s`<br>`67.4 tok/s` | **PASS** `60.4s`<br>**`105.8 tok/s`** | **PASS** `21.8s`<br>`91.8 tok/s` | *(nie test. w serii)* | **`89.3`** / **`135.2`**<br>*(`2.73` / `3.31`)* |
| **`Inkling-2-Mini-oQ4e-mtp-SPLASH`** | `Splash 1.7.5-m1` + `DFlash2` | `23.1 GB` | **3/3 PASS** *(3/4 w `all`)* | **PASS** `142.3s`<br>`72.5 tok/s` | **PASS** `61.5s`<br>**`104.0 tok/s`** | **PASS** `238.6s`<br>**`100.0 tok/s`** @70.8k | *`TIMEOUT 240s`* *(w 1.7.3-m1.1)* | **`97.9`** / **`104.0+`** |
| **`Qwen3.8-27B-Uncensored-MLX-SPLASH`** | `Splash 1.7.4-m1` + `DFlash2` | `27.3 GB` | **3/3 PASS** | **PASS** `210.1s`*<br>`64.5 tok/s` | **PASS** `87.9s`<br>**`88.1 tok/s`** | **PASS** `97.0s`<br>**`83.5 tok/s`** | *(nie test. w serii)* | **`80.5`** / **`118.0`** |
| **`Inkling-2-Mini-oQ4e-mtp`** *(natywny)* | `oMLX 0.8.5rc2` + natywny `DFlash2` (`#5808`) | **`16.3 GB`** | **3/3 PASS** | **PASS** `134.9s`<br>`54.8 tok/s` | **PASS** `69.4s`<br>**`73.3 tok/s`** | **PASS** `106.1s`<br>**`66.4 tok/s`** | *(nie test. w serii)* | **`64.5`** / **`73.3+`**<br>*(DFlash2 `81.1%` / `5.43`)* |
| **`flint-oQ8e`** | `oMLX 0.8.5rc2` + router patch | `39.4 GB` | **2/3 PASS** | **PASS** `89.3s`<br>`63.5 tok/s` | **PASS** `118.0s`<br>`66.4 tok/s` | **FAIL** `190.2s`<br>`65.7 tok/s` | *(nie test. w serii)* | **`65.2`** |
| **`flint-v1.1-MLX-8bit`** | `oMLX 0.8.5rc2` | `39.4 GB` | **1/3 PASS** | **PASS** `101.6s`<br>`64.9 tok/s` | *`TIMEOUT 300s`* *(web search)* | *`TIMEOUT 300s`* *(web search)* | *(nie test. w serii)* | **`64.9`** |
| **`Ternary-Bonsai-2.5-27B-mlx-2bit`** | `oMLX 0.8.5rc2` (2-bit Hadamard VLM) | **`8.3 GB`** | **1/3 PASS** | *`TIMEOUT 300s`*<br>`29.7 tok/s` | *`TIMEOUT 300s`*<br>`29.7 tok/s` | **PASS** `142.3s`<br>`30.1 tok/s` | *(nie test. w serii)* | **`29.9`** |
| **`GLM-5.3-Flash-oQ4e-mtp`** *(test A/B)* | `oMLX 0.8.5` + Lightning MTP | `173.8 GB` | **CanItEdit A/B** | **PASS** *(seria 5.5)* | **PASS** `98.8s`<br>`28.6 tok/s` | *(A/B 2 zad.)* | **PASS** `210.9s`<br>`28.7 tok/s` (`4082` tok.) | **`28.7`** |
| **`ERNIE-5.5-Flash-Preview`** *(test A/B)* | `oMLX 0.8.5` (fix `#5753`) + DSpark | `155.4 GB` | **CanItEdit A/B** | **PASS** `401.4s`<br>`24.8–35.1 tok/s` | **PASS** `77.2s`<br>`32.5 tok/s` *(12L diff)* | *(A/B 2 zad.)* | **PASS** `343.3s`<br>`33.6 tok/s` (`8152` tok.) | **`33.1`** *(DSpark `85.1%`)* |

*\* W czasie `repo` zawarta była jednorazowa kalibracja silnika Splash po aktualizacji.*

#### 🧠 Dlaczego `Qwen4-35B-A3B-oQ8e-mtp` jest Nowym Liderem Lokalnego Kontekstu **1 048 576 (1M)**?

1. **Architektura stworzona pod 1M w 192 GB RAM:** Z `40` warstw modelu aż `30` to warstwy liniowe/GDN o stałym rozmiarze stanu, a jedynie **10 warstw to pełna uwaga KVCache** (`2` głowy KV, `head_dim=256`). Estymator pamięci oMLX wskazuje **`22.73 KB/tok`** (`20.0 GiB` dla surowego FP16 KV przy pełnym `1 048 576`), co przy aktywnej kompresji **8-bit TurboQuant KV** (`turboquant_kv_bits: 8.0`) przekłada się na zaledwie **`~10–12 GiB` pamięci na 1 milion tokenów kontekstu**!
2. **Pełna rezydentność bez offloadu na SSD:** Wagi 8-bit `oQ8e` iMatrix + pełna `23 GB` tablica N-gram PLE (`qwen4_ple_ssd_offload: false`) zajmują **`57.94 GB` RAM**. Razem z pełnym 1M KV Cache daje to **`~70 GB` łącznego zużycia RAM** — pozostawiając **ponad 105 GB wolnego zapasu** pod limitem Metal `186 GB`.
3. **Brak spadku tempa przy głębokim kontekście:** W 9-turowym zadaniu `bugfix_dpll` (`bench_results/20261204_233027`) model utrzymał **`100.8 tok/s`** średnio (szczyt **`130.4 tok/s`** przy `43.2k` z MTP `5.57 tok/cykl` i **`89.2–98.8 tok/s`** przy `47.1k` kontekstu, TTFT `0.56–1.17s`), a w żywej sesji produkcyjnej (2026-12-05) stabilne **`95.8–110.8 tok/s`** na 20k–42k kontekstu.
4. **Spójność 1:1 w całym stosie:** Pełne okno **`1 048 576`** (`max_tokens: 32 768`) jest skonfigurowane jednocześnie w `model_settings*.json` (`oMLX`), `config*.yaml` (`Hermes`) oraz `opencode.json*` (`OpenCode`).
5. **Zweryfikowany workflow 100% offline `Plan (oQ6e) → Build (Qwen4 1M)`:** Pełny raport case study z pilotażu E2E w OpenCode `v2.4.5` (automatyczny swap LRU `oQ6e → Qwen4` w **`16.4s`**, szczyt **`153.9 tok/s`**, `0` błędów `HTTP 507`, 100% ukrytych testów `refactor_tree` PASS) znajduje się w **[`Qwen4.md`](Qwen4.md)**.

---

## 6. Zestawienie Plików Konfiguracyjnych

- `Qwen4.md` – Case study **„Qwen4 na oMLX i Splash”** (matematyka RAM dla okna `1M`, porównanie 5 wariantów Qwen4, wyniki `--stages all`, raport E2E offline `Plan → Build` oraz 4-way test z 30–31.12.2026).
- `hermes_profiles/` – Wersjonowane definicje wszystkich **6 profili Hermes Agent** (`Developer`, `research`, `ops`, `office`, `office-pl`, `assistant`) + `install_profiles.sh`.
- `launchd/llama-swap-config.yaml` / `com.wojcio.llama-swap.plist` – Dynamiczne proxy `llama-swap v287` (`*:8002` → `splash-m1 1.9.3-m1 :8001`, 21 modeli, makra `splash_128g` / `splash_128g_med` / `splash_152g`).
- `config.yaml` / `config.variant1-single-model.yaml` – Konfiguracja Hermesa (`v1.1.2`, schemat `v61`) dla Wariantu 1 (`30` modeli `omlx` + `13` `splash` + `1` `splash_gui`).
- `config.variant2-dual-model.yaml` – Konfiguracja Hermesa dla Wariantu 2.
- `model_settings.json` / `model_settings.variant1-single-model.json` – Ustawienia `32` modeli oMLX dla Wariantu 1 (`1M` dla rodziny `Qwen4`, `NemoChonk-Nano` i `Muse-Glimmer`, `DFlash2` podpięte również dla `Qwen3.8-Flash-Next oQ5e/oQ6e`).
- `model_settings.variant2-dual-model.json` – Ustawienia modeli oMLX dla Wariantu 2 (`Qwen3.8-27B-Uncensored-MLX-SPLASH` jako `pinned`).
- `run-looped-qwen4.sh` – Awaryjny skrypt CLI uruchamiający wybrany z 4 wariantów `Qwen4-35B-A3B` na `Splash M1` (`:8001`, `T=3`, `--offline`).
- `model_profiles.json` – Profile wykonawcze `work`, `turbo`, `setup` (schemat `version: 2`, bez sztywnego limitu głębokości MTP).
- `settings.json` – Globalne parametry serwera oMLX (`0.8.10.dev2`, `cache_compression: true`, limit `186 GB`).
- `switch-variant.sh` – Skrypt przełączania wariantów (`1|2`, `--local|--remote`) i synchronizacji modeli do wszystkich 6 profili agentów (`--sync-profiles`).
