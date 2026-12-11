# Konfiguracja Modeli: Hermes Agent & oMLX

Dokumentacja parametrów kontekstu, okien uwagi oraz parametrów samplingu dla modeli uruchamianych w oMLX i Hermes Agent na platformie Apple Silicon (MLX).

---

## 1. Zestawienie Zbiorcze Modeli

> **Wspólne parametry dla wszystkich modeli:** `min_p: 0.01` oraz `presence_penalty: 0.00` (ochrona struktur JSON/XML przed ucieczką tokenów).

| # | Model (Hugging Face) & Architektura | Okno / Wyjście<br>*(Sliding)* | Sampling<br>*(Temp / TopP / TopK / Rep)* | Akceleracja oMLX 0.8.6rc1 & Przeznaczenie |
| :-: | :--- | :---: | :---: | :--- |
| 0 | [**Qwen4-35B-A3B-oQ8e-mtp**](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ8e-mtp)<br>*(🏆 Qwen 4 MoE VL · 35B/A3B · 8-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | 40 warstw (10 KVCache = ~10–12 GiB @1M z 8-bit KV), 256 eksp. (top-8 = 3B akt.), `oQ8e` iMatrix (**`57.2–57.9 GB` RAM** z pełną tablicą N-gram 23 GB), `trust_remote_code`, `activation_fp16_enabled`, **`RadixArk/Qwen4-35B-A3B-Dflash2`** (**4/4 PASS** w **`401.4s`**, `2.83 tok/cykl`, `bugfix_fs` `25.5s`; z MTP śr. `103.4` / szczyt `153.9 tok/s` w E2E) |
| 0a | [**Qwen4-35B-A3B-Uncensored-oQ4e-mtp**](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp)<br>*(🔓 Qwen 4 MoE VL · Uncensored · 4-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Odcenzurowany Qwen 4 35B-A3B VLM w 4-bit `oQ4e` (**`34.0 GB` RAM**, ~`46 GB` przy pełnym 1M!), `trust_remote_code`, `activation_fp16_enabled`, **`DFlash2`** (`72.5% / 2.88`, `3.60` w `refactor_tree`), **3/3 PASS** w `141.2s` (`bugfix_fs` **`19.9s`**!), śr. **`105.8 tok/s`**, nowy rekord szczytowy **`178.4 tok/s`**! |
| 0b | [**Qwen4-35B-A3B-abliterated-MLX-43GB**](https://huggingface.co/orcarouter/Qwen4-35B-A3B-abliterated-MLX)<br>*(🔓 OrcaRouter Abliterated · mixed 5/6/8-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Oryginalny OrcaRouter Qwen 4 Abliterated bez warstw 4-bit (`484× 8-bit`, `122× 6-bit`, `16× 5-bit`, **`41.7 GB` RAM**, text-only), `trust_remote_code`, `activation_fp16_enabled`, **`incoai/Qwen4-35B-A3B-DFlash2`**, **3/3 PASS** w **`140.1s`** (najmniej tur: `11`, `refactor_tree` w `43.1s`), śr. `81.9` / szczyt **`105.6 tok/s`** |
| 0c | [**Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp**](https://huggingface.co/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp)<br>*(🔓 Huihui Abliterated VLM · 8-bit · 1M · DFlash2)* | **1M** / **32k**<br>*(10/40 KV)* | `0.7` / `0.95` / `20` / `1.05` | Pełny 8-bitowy `oQ8e` abliterated Qwen 4 VLM (**`58.59 GB` RAM**), `trust_remote_code`, `activation_fp16_enabled`, TurboQuant KV 8-bit, długokontekstowy **`incoai/Qwen4-35B-A3B-DFlash2`**, ładowanie `11.0s`, TTFT **`0.23s`**, decode **`147.2 tok/s`** |
| 1 | [**Qwen3.8-Flash-Next-oQ5e-mtp**](https://huggingface.co/GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp)<br>*(Domyślny · Qwen 4 Exp VL)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Format oQ5e iMatrix (typ `vlm`, ~119.9 GB), `activation_fp16_enabled` (2471 tensorów), `attn_fused`, 100 ścieżek Affine `hc_fused`, Lightning MTP (**67.5–97 tok/s**) |
| 2 | [**Qwen3.8-Flash-Next-oQ6e-mtp**](https://huggingface.co/Jundot/Qwen3.8-Flash-Next-oQ6e-mtp)<br>*(Qwen 4 Exp VL · 6-bit)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wyższa precyzja oQ6e iMatrix (typ `vlm`, ~141.1 GB), `activation_fp16_enabled`, `attn_fused`, Affine `hc_fused`, Lightning MTP (**60.6–63.9 tok/s**, TTFT 0.58s) |
| 3 | [**Qwen3.8-Flash-Next-MTPLX-Optimized-Speed**](https://huggingface.co/Youssofal/Qwen3.8-Flash-Next-MTPLX-Optimized-Speed)<br>*(Qwen 4 Exp VL)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | 512 eksp. (top-10), 128 shardów N-gram, `activation_fp16_enabled`, `qwen4_gdn_decode_wide_proj` (Fused GDN/HC FP16), KV 8-bit, **~73.5 tok/s** (~120.8 GB) |
| 4 | [**GLM-5.3-Flash-oQ4e-mtp**](https://huggingface.co/Jundot/GLM-5.3-Flash-oQ4e-mtp)<br>*(GLM 5.3 Next MoE VL · 320B/A18B)* | **256k** / **32k**<br>*(1M native)* | `0.7` / `0.95` / `20` / `1.05` | Kolos 320B MoE (18B akt./tok, 173.9 GB w RAM bez offloadu przy suficie 186 GB), VLM, Fused KDA prework, Lightning MTP (82.5% akceptacji), **25.9–29.9 tok/s**, TTFT **0.17s** |
| 4a | [**Hy4-flash-oQ4h-mtp**](https://huggingface.co/Jundot/Hy4-flash-oQ4h-mtp)<br>*(Tencent Hy4-flash MoE VL · oQ4h)* | **256k** / **32k**<br>*(1M native · SW: 512)* | `0.9` / `1.00` / `0` / `1.05` | 42 warstwy, 512 eksp. (top-16), `oQh` (~123.4 GB RAM), VLM, Engram FP8, Lightning MTP (**84.9%**, `2.96 tok/cykl`), **35.7 tok/s**, PASS `181.7s` (`3505 zn.`, naprawione `#5534`/`#5476` w `0.8.3`) |
| 4a-e | [**ERNIE-5.5-Flash-Preview**](https://huggingface.co/baidu/ERNIE-5.5-Flash-Preview)<br>*(Baidu ERNIE 5.5 MoE · FP4+FP8 · 280B/14B)* | **256k** / **32k**<br>*(1M native · SW: 128)* | `1.0` / `0.95` / `0` / `1.05` | 43 warstwy, 512 eksp. (top-10), FP8+MXFP4 (**`155.4 GB` RAM**), `trust_remote_code: true`, bundled DSpark MTP (**`85.1%` / `3.08 tok/cykl`**), **`24.8–35.1 tok/s`**, PASS `401.4s` (`#5753` naprawione w `0.8.5rc2`) |
| 4b | [**Inkling-2-Mini-oQ4e-mtp**](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp)<br>*(Inkling 2 Loop MoE VL · oMLX 0.8.5rc2 + DFlash2)* | **256k** / **32k**<br>*(1M native · SW: 1024)* | `1.0` / `0.95` / `-` / `1.05` | Lekki VLM MoE (128 eksp. top-8, pętla `3×`, **16.3 GB RAM**), natywny **DFlash2** (`#5808`, `81.1%` / do `95.4%` `5.43 tok/cykl`), **3/3 PASS** (`310.4s`), **`64.5 tok/s` śr.** (`73.3` w `refactor_tree`) |
| 4b-s | [**Inkling-2-Mini-oQ4e-mtp-SPLASH**](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp)<br>*(Inkling 2 Loop MoE VL · Splash 1.7.5-m1)* | **256k** / **32k**<br>*(1M native · SW: 1024)* | `1.0` / `0.95` / `-` / `1.05` | Silnik **Splash `1.7.5-m1`** + `incoai/Inkling-2-Mini-DFlash2` (**23.1 GB RAM**), **3/3 PASS**, śr. **`97.9 tok/s`** (`repo` `72.5`, `refactor_tree` **`104.0`**, `bugfix_fs` **`100.0 tok/s`** @70.8k) |
| 4c | [**Inkling-Small-mxfp4**](https://huggingface.co/mlx-community/Inkling-Small-mxfp4)<br>*(Inkling 1 Small MoE VL · MXFP4)* | **256k** / **32k**<br>*(1M native · SW: 512)* | `1.0` / `0.95` / `-` / `1.05` | Thinking Machines Inkling 1 Small (42 warstwy, 256 eksp. top-6, **130.6 GB RAM**), VLM, MXFP4, **40.2 tok/s**, PASS `124.4s` (`1355 zn.`) |
| 5 | [**gemma-4-12B-it-oQ8e-mtp**](https://huggingface.co/Jundot/gemma-4-12B-it-oQ8e-mtp)<br>*(Gemma 4 Unified · Any-to-Any)* | **256k** / **32k**<br>*(SW: 512)* | `0.7` / `0.95` / `64` / `1.05` | Multimodalny tekst/obraz/audio (~13.0 GB RAM), `activation_fp16_enabled`, TurboQuant KV 8-bit, Lightning MTP (80.3–92.4%, do `d8`), **51.4–68.4 tok/s** |
| 6 | [**gemma-4-31B-it-oQ6e-mtp**](https://huggingface.co/Jundot/gemma-4-31B-it-oQ6e-mtp)<br>*(Gemma 4 Dense VL · 31B)* | **256k** / **32k**<br>*(SW: 1024)* | `0.7` / `0.95` / `64` / `1.05` | Gęsty 31B VLM (~26.3 GB RAM), `activation_fp16_enabled` (+42% speedup), `gemma4_verify_kernel`, TurboQuant KV 8-bit, Lightning MTP (88.4%, `4.38 tok/cykl`), **32.4–34.0 tok/s** |
| 7 | [**Ternary-Bonsai-2.5-27B-mlx-2bit**](https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit)<br>*(Prism Hadamard Qwen 3.5 VL · v2.5)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Ultralekki 2-bit Hadamard 27B VLM (**`8.26 GB` RAM**), TurboQuant KV 8-bit, **`29.7–30.2 tok/s`** (`bugfix_fs` PASS `142.3s`; dla `--variant high` długi `<think>`) |
| 7a | [**Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed**](https://huggingface.co/Youssofal/Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed)<br>*(Prism Hadamard Qwen 3.5 VL)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Ultralekki 2-bit Hadamard 27B VLM (zaledwie **8.23 GB RAM**, automatyczne zwolnienie 420 MB biasów t5), TurboQuant KV 8-bit, **31.4 tok/s**, TTFT 0.77s |
| 8 | [**Nanbeige4.3-33B-MLX-6bit**](https://huggingface.co/PocketAiHub/Nanbeige4.3-33B-MLX-6bit)<br>*(Llama Dense 33B · 512k)* | **512k** / **32k**<br>*(Dense)* | `0.6` / `0.95` / `20` / `1.05` | Gęsty 33B model agentowy i programistyczny (~25.2 GB RAM) z gigantycznym oknem **524 288 tokenów (512k)**, TurboQuant KV 8-bit (`skip_last`), **19.6 tok/s** |
| 9 | [**flint-v1.1-MLX-8bit**](https://huggingface.co/lmstudio-community/flint-v1.1-MLX-8bit)<br>*(Recursive Flint v1.1 MoE · 8-bit)* | **256k** / **32k**<br>*(SW: 513)* | `0.6` / `0.95` / `20` / `1.05` | Nowy Flint v1.1 (49 warstw, 256 eksp. top-6, ~`39.4 GiB`, `64.9 tok/s` w `repo`); uwaga: skłonność do web-search reward hackingu w otwartym benchmarku |
| 9a | [**flint-oQ8e**](https://huggingface.co/mlx-community/flint-oQ8e)<br>*(Recursive Flint MoE)* | **256k** / **32k**<br>*(SW: 513)* | `0.6` / `0.95` / `20` / `1.05` | MoE 39.8B (256 eksp., top-6 = 2.5B akt./tok), oQ8e iMatrix, dedykowany kernel MoE decode patch (`omlx_flint_router_topk`), reasoning `<think>`, **`63.5–74.1 tok/s`** (`2/3 PASS`, ~39.4 GB) |
| 10 | [**Qwen3.8-27B-Coder390-...-MTP-DFlash2**](https://huggingface.co/nerkyor/Qwen3.8-27B-Coder390-EfficientThink-Opus5.5-GPT6Astra-Grok4.7-DSV4Pro-K3-SFT-RLOO-MTP-DFlash2)<br>*(Qwen 3.5 Dense VL · BF16)* | **256k** / **32k**<br>*(Dense)* | `0.6` / `0.95` / `40` / `1.05` | Wagi BF16 (~30.6 GB), VLM, natywne Lightning MTP (`mtp-bf16`), `activation_fp16_enabled`, KV 8-bit (`skip_last`), **34.6 tok/s**, destylacja Opus 5.5 / GPT-6 / Grok 4.7 |
| 11 | [**Qwen3.8-27B-Uncensored-MLX-SPLASH**](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX)<br>*(Qwen 3.5 Dense · Splash 1.7.4-m1)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Silnik **Splash `1.7.4-m1`** (Metal/ANE FFN split `0.26`, One memory ledger, DFlash2 draft), **3/3 PASS**, **`80.5 tok/s` śr.** (szczyt **`118.0 tok/s`**, `88.1` w `refactor_tree`, `83.5` w `bugfix_fs`), kompresor Wariantu 2 |
| 12 | [**Qwen3.8-27B-Uncensored-MLX**](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX)<br>*(Qwen 3.5 Dense)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Lekki model (~15 GB), natywne spekulatywne dekodowanie DFlash2 (`Qwen3.8-27B-DFlash2`), TurboQuant KV 8-bit (`skip_last`) |
| 13 | [**DeepSeek-V4-Flash-0731-MXFP4-MLX**](https://huggingface.co/TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX)<br>*(DeepSeek V4 MoE)* | **256k** / **32k**<br>*(SW: 128)* | `0.6` / `0.95` / `40` / `1.00` | YaRN RoPE (factor 16), SW 128, embedded DSpark MTP (depth 3), `fp16` KV (*attention sinks*), 31–34.6 tok/s (<45k) / ~21–24 tok/s (>210k), ~159 GB |
| 14 | [**DeepSeek-V4-Flash-0731-AWQ**](https://huggingface.co/True2456/DeepSeek-V4-Flash-0731-AWQ)<br>*(DeepSeek V4 MoE)* | **256k** / **32k**<br>*(SW: 128)* | `0.6` / `0.95` / `40` / `1.00` | YaRN RoPE (factor 16), sliding window 128, Lightning MTP, MLA Latent Attention (~100 GB) |
| 15 | [**[HDD] MiniMax-M3-ConfigI-MLX**](https://huggingface.co/thetom-ai/MiniMax-M3-ConfigI-MLX)<br>*(MiniMax M3 MoE VL · Archiwum HDD)* | **128k** / **32k**<br>*(SW: 128)* | `1.0` / `0.95` / `40` / `1.00` | 60 warstw, 128 ekspertów (top-4), sparse attention, kwantyzacja ConfigI, parser `minimax_m3` (`<mm:think>`), podlinkowany na `/Volumes/Seagate_Expansion_Drive/LLM` (~156 GB; w oMLX 0.8.0 naprawiono `#5233`: masked sparse fallback >4k tok, `25.1 tok/s`) |
| 16 | [**Ornith-1.5-35B-A3B-Abliterated-MLX-BF16**](https://huggingface.co/PocketAiHub/Ornith-1.5-35B-A3B-Abliterated-MLX-BF16)<br>*(Qwen 3.5 MoE)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Model MoE BF16 bez cenzury z pełnym oknem 256k, TurboQuant KV 8-bit (`skip_last`), Fused MoE Gate/Up (~70 GB) |
| 17 | [**Step-3.5-Flash-4bit**](https://huggingface.co/mlx-community/Step-3.5-Flash-4bit)<br>*(Step 3.5 MoE)* | **256k** / **32k**<br>*(SW: 512)* | `0.6` / `0.95` / `20` / `1.05` | Llama3 RoPE scaling (2.0x), sliding window 512, TurboQuant KV 8-bit (`skip_last`), Fused MoE Gate/Up (~45 GB) |
| 18 | [**Laguna-S-2.1-MLX-8bit**](https://huggingface.co/Vontra/Laguna-S-2.1-MLX-8bit)<br>*(Laguna MoE)* | **256k** / **32k**<br>*(SW: 512)* | `0.7` / `0.95` / `20` / `1.05` | Sliding window 512, natywny parser `laguna` w oMLX 0.7.2+, Fused MoE Gate/Up, TurboQuant KV 8-bit (`skip_last`) (~25 GB) |
| 19 | [**UI-Venus-1.5-30B-A3B-qx86-hi-mlx**](https://huggingface.co/nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx)<br>*(Qwen 3 VL MoE)* | **256k** / **16k**<br>*(Dense)* | `0.7` / `0.80` / `20` / `1.00` | Model multimodalny Vision / UI, typ `vlm`, TurboQuant KV 8-bit (`skip_last`) (~30 GB) |
| 20 | [**olmOCR-2-7B-1025-8bit**](https://huggingface.co/mlx-community/olmOCR-2-7B-1025-8bit)<br>*(Qwen 2.5 VL)* | **128k** / **8k**<br>*(Dense)* | `0.2` / `0.90` / `20` / `1.05` | Model VLM do zaawansowanego OCR dokumentów PDF, tabel, wzorów i układów wielokolumnowych (~8.8 GB) |
| 21 | [**Unlimited-OCR-8bit**](https://huggingface.co/mlx-community/Unlimited-OCR-8bit)<br>*(UnlimitedOCR MoE)* | **32k** / **8k**<br>*(SW: 128)* | `0.2` / `0.90` / `20` / `1.05` | Model VLM OCR bez limitu rozdzielczości obrazu (downsampling/tiling 2D), odczyt faktur i etykiet (`trust_remote_code`, ~3.7 GB) |
| 21a | [**granite-docling-v2-2b-mlx**](https://huggingface.co/ibm-granite/granite-docling-v2-2b-mlx)<br>*(IBM Granite Docling v2 · 8-bit MLX)* | **128k** / **8k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Oficjalny 8-bitowy port MLX IBM do konwersji dokumentów PDF/obrazów na DocLang (tekst, tabele, wzory, układ), `VLMBatchedEngine`, **`2.85 GB` RAM**, `49.9 tok/s` |
| 21b | [**kev-9b-8bit**](https://huggingface.co/mlx-community/kev-9b-8bit)<br>*(Qwen 3.5-9B Decision/Classifier · 8-bit MLX)* | **256k** / **4k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Wyspecjalizowany, kalibrowany model decyzyjny/klasyfikator (`jaredpalmer/kev-9b`, `qwen3_5`, `enable_thinking: false`), **`8.99 GB` RAM**, ładowanie `3.5s`, TTFT `0.28s`, prompt eval `222.9 tok/s` |
| 21c | [**Unlimited-OCR-2-8bit**](https://huggingface.co/mlx-community/Unlimited-OCR-2-8bit)<br>*(Baidu Unlimited-OCR v2 · 8-bit MLX)* | **128k** / **8k**<br>*(DASH)* | `0.0` / `1.00` / `0` / `1.00` | Upgrade v1→v2 do parsowania wielostronicowych PDF/faktur z bounding-boxami (`<PAGE><BLOCK>...`, prompt `"Multi page parsing."`), **`3.72 GB` RAM**, TTFT **`0.25s`**, **`170.1 tok/s`** |
| 21d | [**GLM-OCR-8bit**](https://huggingface.co/mlx-community/GLM-OCR-8bit)<br>*(ZAI GLM-OCR · 1.1B 8-bit MLX)* | **128k** / **8k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Ultralekki, błyskawiczny VLM OCR (`glm_ocr`, prompt `"Text Recognition:"`), **`1.51 GB` RAM**, ładowanie `1.32s`, **`221.1 tok/s`** |
| 21e | [**offstage-macos-cua-v2-8b-mlx-8bit**](https://huggingface.co/exla-ai/offstage-macos-cua-v2-8b-mlx-8bit)<br>*(Exla macOS CUA v2 · Qwen3-VL 8B)* | **32k** / **4k**<br>*(Dense)* | `0.0` / `1.00` / `0` / `1.00` | Natywny model macOS visual grounding / GUI CUA (`qwen3_vl`), **`9.26 GB` RAM**, ładowanie `2.22s`, **`61.6 tok/s`**, TTFT `1.11s` |
| 22 | [**[HDD] Qwen3.5-122B-A10B-MLX-9bit**](https://huggingface.co/inferencerlabs/Qwen3.5-122B-A10B-MLX-9bit)<br>*(Qwen 3.5 MoE · Archiwum HDD)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | TurboQuant KV 8-bit (`skip_last`), Fused MoE Gate/Up, parser `qwen_3_5`, podlinkowany na `/Volumes/Seagate_Expansion_Drive/LLM` (~128 GB) |
| 23 | [**[HDD] Qwen3-Coder-Next-MLX-9bit**](https://huggingface.co/inferencerlabs/Qwen3-Coder-Next-MLX-9bit)<br>*(Qwen 3 Next Coder · Archiwum HDD)* | **256k** / **32k**<br>*(Dense)* | `0.6` / `0.95` / `40` / `1.05` | RoPE theta 5M, TurboQuant KV 8-bit (`skip_last`), Fused MoE Gate/Up, podlinkowany na `/Volumes/Seagate_Expansion_Drive/LLM` (~83 GB) |
| 24 | [**[HDD] Qwen3-235B-A22B-MLX-4bit**](https://huggingface.co/Qwen/Qwen3-235B-A22B-MLX-4bit)<br>*(Qwen 3 MoE · Archiwum HDD)* | **40k** / **8k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Natywne okno bazowe 40 960 tokenów, TurboQuant KV 8-bit (`skip_last`), podlinkowany na `/Volumes/Seagate_Expansion_Drive/LLM` (~116 GB) |
| 25 | [**[HDD] Qwen3.8-27B-FP16_huzar_v1**](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1)<br>*(Qwen 3.5 Dense FP16 · Archiwum HDD)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wersja FP16 Huzar v1 podlinkowana na `/Volumes/Seagate_Expansion_Drive/LLM` (~54 GB) |
| 26 | [**[HDD] Qwen3.8-27B-FP16_huzar_v1-SPLASH**](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1)<br>*(Splash · Archiwum HDD)* | **256k** / **32k**<br>*(Dense)* | `0.7` / `0.95` / `20` / `1.05` | Wariant Splash dla FP16 Huzar podlinkowany na `/Volumes/Seagate_Expansion_Drive/LLM` |

---

## 2. Bezpośrednie Linki do Repozytoriów Hugging Face

Wszystkie modele znajdują się w lokalnym katalogu bazowym `~/.lmstudio/models/<Organizacja>/<Nazwa_Modelu>` (modele `[HDD]` są dowiązaniami symbolicznymi do `/Volumes/Seagate_Expansion_Drive/LLM/<Organizacja>/<Nazwa_Modelu>`):

| # | Identyfikator w oMLX / Hermes (`-m`) | Repozytorium Hugging Face | Format / Rozmiar |
| :-: | :--- | :--- | :--- |
| 0 | `Qwen4-35B-A3B-oQ8e-mtp` | [mlx-community/Qwen4-35B-A3B-oQ8e-mtp](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ8e-mtp) | MLX oQ8e Qwen 4 35B-A3B VLM + DFlash2 (~57.2 GB RAM) |
| 0a | `Qwen4-35B-A3B-Uncensored-oQ4e-mtp` | [dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp) | MLX oQ4e Qwen 4 Uncensored VLM + DFlash2 (~34.0 GB RAM) |
| 0b | `Qwen4-35B-A3B-abliterated-MLX-43GB` | [orcarouter/Qwen4-35B-A3B-abliterated-MLX](https://huggingface.co/orcarouter/Qwen4-35B-A3B-abliterated-MLX) | MLX mixed 5/6/8-bit Abliterated + DFlash2 (~41.7 GB RAM) |
| 0c | `Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp` | [mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp](https://huggingface.co/mlx-community/Huihui-Qwen4-35B-A3B-abliterated-oQ8e-mtp) | MLX oQ8e Abliterated Qwen 4 VLM + incoai DFlash2 (~58.6 GB RAM) |
| 1 | `Qwen3.8-Flash-Next-oQ5e-mtp` | [GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp](https://huggingface.co/GBP-DE/Qwen3.8-Flash-Next-oQ5e-mtp) | MLX oQ5e iMatrix MTP (~119.9 GB) |
| 2 | `Qwen3.8-Flash-Next-oQ6e-mtp` | [Jundot/Qwen3.8-Flash-Next-oQ6e-mtp](https://huggingface.co/Jundot/Qwen3.8-Flash-Next-oQ6e-mtp) | MLX oQ6e iMatrix MTP (~141.1 GB) |
| 3 | `Qwen3.8-Flash-Next-MTPLX-Optimized-Speed` | [Youssofal/Qwen3.8-Flash-Next-MTPLX-Optimized-Speed](https://huggingface.co/Youssofal/Qwen3.8-Flash-Next-MTPLX-Optimized-Speed) | MLX MTPLX Speed (~120.8 GB) |
| 4 | `GLM-5.3-Flash-oQ4e-mtp` | [Jundot/GLM-5.3-Flash-oQ4e-mtp](https://huggingface.co/Jundot/GLM-5.3-Flash-oQ4e-mtp) | MLX oQ4e 320B MoE MTP (~173.9 GB) |
| 4a | `Hy4-flash-oQ4h-mtp` | [Jundot/Hy4-flash-oQ4h-mtp](https://huggingface.co/Jundot/Hy4-flash-oQ4h-mtp) | MLX oQ4h Hy4-flash VLM MTP (~123.6 GB) |
| 4a-e | `ERNIE-5.5-Flash-Preview` | [baidu/ERNIE-5.5-Flash-Preview](https://huggingface.co/baidu/ERNIE-5.5-Flash-Preview) | FP8 + MXFP4 ERNIE 5.5 MoE DSpark (~162.2 GB) |
| 4b | `Inkling-2-Mini-oQ4e-mtp` | [mlx-community/Inkling-2-Mini-oQ4e-mtp](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp) | MLX oQ4e Inkling 2 Mini VLM + natywny DFlash2 (~16.3 GB) |
| 4b-s | `Inkling-2-Mini-oQ4e-mtp-SPLASH` | [mlx-community/Inkling-2-Mini-oQ4e-mtp](https://huggingface.co/mlx-community/Inkling-2-Mini-oQ4e-mtp) | Splash 1.7.5-m1 + `incoai/Inkling-2-Mini-DFlash2` (~23.1 GB) |
| 4c | `Inkling-Small-mxfp4` | [mlx-community/Inkling-Small-mxfp4](https://huggingface.co/mlx-community/Inkling-Small-mxfp4) | MLX MXFP4 Inkling 1 Small VLM (~130.6 GB) |
| 5 | `gemma-4-12B-it-oQ8e-mtp` | [Jundot/gemma-4-12B-it-oQ8e-mtp](https://huggingface.co/Jundot/gemma-4-12B-it-oQ8e-mtp) | MLX oQ8e Any-to-Any MTP (~13.0 GB) |
| 6 | `gemma-4-31B-it-oQ6e-mtp` | [Jundot/gemma-4-31B-it-oQ6e-mtp](https://huggingface.co/Jundot/gemma-4-31B-it-oQ6e-mtp) | MLX oQ6e Dense VLM MTP (~26.3 GB) |
| 7 | `Ternary-Bonsai-2.5-27B-mlx-2bit` | [prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit](https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-mlx-2bit) | MLX 2-bit Hadamard VLM (~8.26 GB) |
| 7a | `Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed` | [Youssofal/Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed](https://huggingface.co/Youssofal/Ternary-Bonsai-2-27B-MTPLX-Optimized-Speed) | MLX 2-bit Hadamard VLM (~8.23 GB) |
| 8 | `Nanbeige4.3-33B-MLX-6bit` | [PocketAiHub/Nanbeige4.3-33B-MLX-6bit](https://huggingface.co/PocketAiHub/Nanbeige4.3-33B-MLX-6bit) | MLX 6-bit Dense 512k (~25.2 GB) |
| 9 | `flint-v1.1-MLX-8bit` | [lmstudio-community/flint-v1.1-MLX-8bit](https://huggingface.co/lmstudio-community/flint-v1.1-MLX-8bit) | MLX 8-bit Flint v1.1 MoE (~39.4 GB) |
| 9a | `flint-oQ8e` | [mlx-community/flint-oQ8e](https://huggingface.co/mlx-community/flint-oQ8e) | MLX oQ8e MoE (~39.4 GB) |
| 10 | `Qwen3.8-27B-Coder390-EfficientThink-Opus5.5-`<br>`GPT6Astra-Grok4.7-DSV4Pro-K3-SFT-RLOO-MTP-DFlash2` | [nerkyor/Qwen3.8-27B-Coder390-...-MTP-DFlash2](https://huggingface.co/nerkyor/Qwen3.8-27B-Coder390-EfficientThink-Opus5.5-GPT6Astra-Grok4.7-DSV4Pro-K3-SFT-RLOO-MTP-DFlash2) | MLX BF16 VLM (~30.6 GB) |
| 11 | `Qwen3.8-27B-Uncensored-MLX-SPLASH` | [orcarouter/Qwen3.8-27B-Uncensored-MLX](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX) | Splash 1.7.5-m1 + DFlash2 (~15 GB) |
| 12 | `Qwen3.8-27B-Uncensored-MLX` | [orcarouter/Qwen3.8-27B-Uncensored-MLX](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored-MLX) | MLX Dense 4-bit (~15 GB) |
| 13 | `DeepSeek-V4-Flash-0731-MXFP4-MLX` | [TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX](https://huggingface.co/TensorFold/DeepSeek-V4-Flash-0731-MXFP4-MLX) | MLX MXFP4 MoE (~159 GB) |
| 14 | `DeepSeek-V4-Flash-0731-AWQ` | [True2456/DeepSeek-V4-Flash-0731-AWQ](https://huggingface.co/True2456/DeepSeek-V4-Flash-0731-AWQ) | AWQ / MLX MoE (~100 GB) |
| 15 | `MiniMax-M3-ConfigI-MLX` | [thetom-ai/MiniMax-M3-ConfigI-MLX](https://huggingface.co/thetom-ai/MiniMax-M3-ConfigI-MLX) | MLX ConfigI MoE VL (~156 GB) |
| 16 | `Ornith-1.5-35B-A3B-Abliterated-MLX-BF16` | [PocketAiHub/Ornith-1.5-35B-A3B-Abliterated-MLX-BF16](https://huggingface.co/PocketAiHub/Ornith-1.5-35B-A3B-Abliterated-MLX-BF16) | MLX BF16 MoE (~70 GB) |
| 17 | `Step-3.5-Flash-4bit` | [mlx-community/Step-3.5-Flash-4bit](https://huggingface.co/mlx-community/Step-3.5-Flash-4bit) | MLX 4-bit MoE (~45 GB) |
| 18 | `Laguna-S-2.1-MLX-8bit` | [Vontra/Laguna-S-2.1-MLX-8bit](https://huggingface.co/Vontra/Laguna-S-2.1-MLX-8bit) | MLX 8-bit MoE (~25 GB) |
| 19 | `UI-Venus-1.5-30B-A3B-qx86-hi-mlx` | [nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx](https://huggingface.co/nightmedia/UI-Venus-1.5-30B-A3B-qx86-hi-mlx) | MLX qx86 Vision (~30 GB) |
| 20 | `olmOCR-2-7B-1025-8bit` | [mlx-community/olmOCR-2-7B-1025-8bit](https://huggingface.co/mlx-community/olmOCR-2-7B-1025-8bit) | MLX 8-bit VLM (~8.8 GB) |
| 21 | `Unlimited-OCR-8bit` | [mlx-community/Unlimited-OCR-8bit](https://huggingface.co/mlx-community/Unlimited-OCR-8bit) | MLX 8-bit MoE VLM (~3.7 GB) |
| 21a | `granite-docling-v2-2b-mlx` | [ibm-granite/granite-docling-v2-2b-mlx](https://huggingface.co/ibm-granite/granite-docling-v2-2b-mlx) | MLX 8-bit IBM Docling VLM (~2.85 GB RAM) |
| 21b | `kev-9b-8bit` | [mlx-community/kev-9b-8bit](https://huggingface.co/mlx-community/kev-9b-8bit) | MLX 8-bit Qwen3.5-9B Decision/Classifier (~8.99 GB RAM) |
| 21c | `Unlimited-OCR-2-8bit` | [mlx-community/Unlimited-OCR-2-8bit](https://huggingface.co/mlx-community/Unlimited-OCR-2-8bit) | MLX 8-bit Baidu Unlimited-OCR v2 (~3.72 GB RAM) |
| 21d | `GLM-OCR-8bit` | [mlx-community/GLM-OCR-8bit](https://huggingface.co/mlx-community/GLM-OCR-8bit) | MLX 8-bit ZAI GLM-OCR 1.1B (~1.51 GB RAM) |
| 21e | `offstage-macos-cua-v2-8b-mlx-8bit` | [exla-ai/offstage-macos-cua-v2-8b-mlx-8bit](https://huggingface.co/exla-ai/offstage-macos-cua-v2-8b-mlx-8bit) | MLX 8-bit Exla macOS CUA v2 Qwen3-VL (~9.26 GB RAM) |
| 22 | `Qwen3.5-122B-A10B-MLX-9bit` *(`[HDD]`)* | [inferencerlabs/Qwen3.5-122B-A10B-MLX-9bit](https://huggingface.co/inferencerlabs/Qwen3.5-122B-A10B-MLX-9bit) | MLX 9-bit MoE (~128 GB · USB-C HDD) |
| 23 | `Qwen3-Coder-Next-MLX-9bit` *(`[HDD]`)* | [inferencerlabs/Qwen3-Coder-Next-MLX-9bit](https://huggingface.co/inferencerlabs/Qwen3-Coder-Next-MLX-9bit) | MLX 9-bit MoE (~83 GB · USB-C HDD) |
| 24 | `Qwen3-235B-A22B-MLX-4bit` *(`[HDD]`)* | [Qwen/Qwen3-235B-A22B-MLX-4bit](https://huggingface.co/Qwen/Qwen3-235B-A22B-MLX-4bit) | MLX 4-bit MoE (~116 GB · USB-C HDD) |
| 25 | `Qwen3.8-27B-FP16_huzar_v1` *(`[HDD]`)* | [orcarouter/Qwen3.8-27B-FP16_huzar_v1](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1) | MLX Dense FP16 (~54 GB · USB-C HDD) |
| 26 | `Qwen3.8-27B-FP16_huzar_v1-SPLASH` *(`[HDD]`)* | [orcarouter/Qwen3.8-27B-FP16_huzar_v1](https://huggingface.co/orcarouter/Qwen3.8-27B-FP16_huzar_v1) | Splash Dense FP16 (~54 GB · USB-C HDD) |
| *LoRA* | `salakash/Minimalism` *(Adapter)* | [salakash/Minimalism](https://huggingface.co/salakash/Minimalism) | LoRA Adapter (Qwen2.5-0.5B) |
| *Draft* | `RadixArk/Qwen4-35B-A3B-Dflash2` *(Drafter)* | [RadixArk/Qwen4-35B-A3B-Dflash2](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2) | BF16 DFlash2 Drafter dla Qwen 4 (`0.79 GB`) |
| *Loop* | `sliderforthewin/Looped-Qwen4-35B-A3B` *(Adapter)* | [sliderforthewin/Looped-Qwen4-35B-A3B](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B) | Pure-Recurrence Loop Adapter (`0.35 GB`, Splash `1.7.7+` `--loop-adapter`) |

---

## 3. Warianty Architektury Kompresora w Hermesie

Dostępne są dwa zoptymalizowane warianty konfiguracji:

### 🏆 Wariant 1: Zero-Swap Dynamic (Domyślny & Rekomendowany: Kompresor = Model Sesji)
* **Model główny:** Dowolny z **35 modeli w Hermesie (37 w oMLX)** — domyślnie `Qwen3.8-Flash-Next-oQ5e-mtp`, a jako **nowy lider 1M kontekstu** rekomendowany **`Qwen4-35B-A3B-oQ8e-mtp`** (`1 048 576` tokenów) oraz odcenzurowane Qwen 4 (`43GB` / `Uncensored-oQ4e`, wszystkie `1M` + `DFlash2`)
* **Kompresor (`auxiliary.compression`):** `provider: auto`, `model: ""`
* **Zasada działania:** Hermes dynamicznie używa do kompresji tego samego modelu, który aktualnie prowadzi konwersację (`Qwen4-35B-A3B-oQ8e-mtp`, `Qwen3.8-Flash-Next`, `GLM-5.3-Flash`, `Hy4-flash`, `ERNIE-5.5-Flash-Preview`, `Inkling-Small`, `Inkling-2-Mini`, `Gemma 4`, `flint-oQ8e` itd.).
* **Zalety:**
  - **0 sekund opóźnienia przełączania modeli (Zero Swap)** – model jest już w RAM i w pamięci podręcznej KV.
  - Pełna dynamika: zmiana modelu w Hermesie automatycznie zmienia model wykonujący kompresję.
  - 100% zgodność z regułą pojedynczego modelu w RAM (`len(loaded) <= 1`, sufit pamięci oMLX `186 GB`).

### ⚡ Wariant 2: Dual-Model Resident (Szybki Dedykowany Kompresor 27B)
* **Model główny:** `Qwen3.8-Flash-Next-oQ5e-mtp` (256k, ~119.9 GB) lub `Qwen4-35B-A3B-oQ8e-mtp` (1M, ~57.9 GB)
* **Kompresor (`auxiliary.compression`):** `Qwen3.8-27B-Uncensored-MLX-SPLASH` (256k, ~15 GB, silnik **Splash 1.7.5-m1**)
* **Zasada działania:** Dedykowany, mniejszy model 27B realizuje podsumowania kontekstu napędzany ultraszybkim silnikiem Splash 1.7.5-m1 z podziałem GPU/ANE (`share 0.26`), zarządcą pamięci `One memory ledger`, optymalizacją `Idle KV` oraz akceleracją spekulatywną DFlash2 (`3.5–3.92` tok/cykl).
* **Integracja z Watchdogiem:** Model 27B Splash ma ustawioną flagę `"is_pinned": true` w `model_settings.json`, dzięki czemu demon Watchdoga nie wyładowuje go z pamięci obok modelu głównego.
* **Pamięć RAM:** ~120 GB (`Flash-Next-oQ5e`) + 15 GB (`27B Splash`) + ~1.3 GB (`DFlash2 draft`) = **~136.3 GB** (dla `Qwen4-35B-A3B-oQ8e-mtp` zaledwie **~74.5 GB**, zostawiając ponad 100 GB zapasu pod limitem `186 GB`).
* **Zalety:** Błyskawiczny prefill (+29% na 16K od `1.7.4-m1`), generowanie **`80.5 tok/s` śr.** (do **`118.0 tok/s`**), minimalny TTFT **0.25–0.31s** i zerowe obciążenie głównego modelu podczas kompresji.
* **Ograniczenie:** Wariant 2 nie powinien być używany z gigantami >150 GB (`GLM-5.3-Flash-oQ4e-mtp` 173.9 GB, `ERNIE-5.5-Flash-Preview` 155.4 GB, `DeepSeek-V4-Flash MXFP4` 159 GB, `MiniMax-M3` 156 GB), dla których należy aktywować Wariant 1 (Zero-Swap).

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

- `Qwen4.md` – Case study **„Qwen4 na oMLX”** (matematyka RAM dla okna `1M`, wyniki `--stages all` oraz raport E2E offline `Plan → Build`).
- `config.yaml` / `config.variant1-single-model.yaml` – Konfiguracja Hermesa dla Wariantu 1.
- `config.variant2-dual-model.yaml` – Konfiguracja Hermesa dla Wariantu 2.
- `model_settings.json` / `model_settings.variant1-single-model.json` – Ustawienia modeli oMLX dla Wariantu 1 (`1M` dla `Qwen4-35B-A3B-oQ8e-mtp`, `512k` dla `Nanbeige4.3`, `256k` dla pozostałych).
- `model_settings.variant2-dual-model.json` – Ustawienia modeli oMLX dla Wariantu 2 (`Qwen 27B Splash` jako `pinned`).
- `model_profiles.json` – Profile wykonawcze `work`, `turbo`, `setup` (schemat `version: 2`, bez sztywnego limitu głębokości MTP).
- `settings.json` – Globalne parametry serwera oMLX (`0.8.5`, limit `186 GB`).
- `switch-variant.sh` – Skrypt przełączania wariantów (z zachowaniem lokalnych kluczy API).
