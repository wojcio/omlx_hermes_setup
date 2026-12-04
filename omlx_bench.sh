#!/usr/bin/env bash
set -euo pipefail

# omlx_bench.sh — Wieloetapowy benchmark lokalnych modeli oMLX (bez [HDD] w nazwie)
# przez OpenCode CLI.
#
# Dostepne etapy (--stages):
#   repo          (domyslny) Opis repozytorium: "describe the repo in this directory "
#   refactor_tree HF nuprl/CanItEdit 24_tree_abstractions (refaktoring OOP, ukryte testy)
#   bugfix_fs     HF nuprl/CanItEdit 104_filesystem (naprawa rekurencji, ukryte testy)
#   bugfix_dpll   HF nuprl/CanItEdit 85_dpll (bugfix SAT-solvera DPLL, ukryte testy)
#   canitedit     Alias dla: refactor_tree,bugfix_fs,bugfix_dpll
#   all           Alias dla: repo,refactor_tree,bugfix_fs,bugfix_dpll
#
# Przyklady:
#   ./omlx_bench.sh --dry-run
#   ./omlx_bench.sh --stages all --dry-run
#   ./omlx_bench.sh --only Inkling-2-Mini-oQ4e-mtp-SPLASH --stages all --variant high --archive
#   ./omlx_bench.sh --only GLM-5.3-Flash,ERNIE-5.5 --stages canitedit --variant high --timeout 360

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export OMLX_BENCH_SCRIPT_DIR="$SCRIPT_DIR"

exec python3 - "$@" <<'PY'
import argparse
import datetime
import json
import os
import pathlib
import re
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request


DEFAULT_PROMPT = "describe the repo in this directory "
DEFAULT_OPENCODE_CONFIG = pathlib.Path.home() / ".config/opencode/opencode.json"
DEFAULT_OMLX_SETTINGS = pathlib.Path.home() / ".omlx/settings.json"
DEFAULT_OMLX_MODEL_SETTINGS = pathlib.Path.home() / ".omlx/model_settings.json"
DEFAULT_OMLX_LOG = pathlib.Path.home() / ".omlx/logs/server.log"
DEFAULT_OPENCODE_DB = pathlib.Path.home() / ".local/share/opencode/opencode.db"
SCRIPT_DIR = pathlib.Path(os.environ.get("OMLX_BENCH_SCRIPT_DIR", os.getcwd()))
DEFAULT_TASKS_DIR = SCRIPT_DIR / "bench_tasks/canitedit"

CANITEDIT_STAGES = ["refactor_tree", "bugfix_fs", "bugfix_dpll"]
ALL_STAGES = ["repo", *CANITEDIT_STAGES]

ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def parse_args():
    p = argparse.ArgumentParser(
        prog="omlx_bench.sh",
        description="Wieloetapowy benchmark OpenCode x oMLX (opis repo + zadania HF nuprl/CanItEdit).",
    )
    p.add_argument(
        "--stages",
        default="repo",
        help="Etapy do uruchomienia: repo (domyslnie), canitedit, all, lub lista po przecinku (np. repo,refactor_tree,bugfix_fs,bugfix_dpll)",
    )
    p.add_argument("--tasks-dir", default=str(DEFAULT_TASKS_DIR), help="Katalog z zamrozonymi zadaniami JSON CanItEdit")
    p.add_argument("--prompt", default=DEFAULT_PROMPT, help="Prompt dla etapu 'repo'")
    p.add_argument("--dir", default=os.getcwd(), help="Katalog repozytorium dla etapu 'repo'")
    p.add_argument("--config", default=str(DEFAULT_OPENCODE_CONFIG), help="Sciezka do opencode.json")
    p.add_argument("--provider", default="omlx", help="ID providera w opencode.json (domyslnie: omlx)")
    p.add_argument("--variant", default="", help="Opcjonalny wariant OpenCode (np. high, medium, low)")
    p.add_argument("--timeout", type=int, default=480, help="Limit czasu na 1 etap w sekundach (domyslnie: 480)")
    p.add_argument("--only", default="", help="Lista ID modeli (lub fragmentow) po przecinku do uruchomienia")
    p.add_argument("--skip", default="", help="Lista ID modeli (lub fragmentow) po przecinku do pominiecia")
    p.add_argument("--skip-ocr", action="store_true", help="Pomin wyspecjalizowane modele OCR (olmOCR, Unlimited-OCR)")
    p.add_argument("--archive", action="store_true", help="Oznacz sesje w OpenCode jako zarchiwizowane (--archived)")
    p.add_argument("--no-unload", action="store_true", help="Nie wyładowuj modeli z oMLX pomiedzy modelami")
    p.add_argument("--out-dir", default="", help="Katalog wynikow (domyslnie: ./bench_results/<timestamp>)")
    p.add_argument("--dry-run", action="store_true", help="Pokaz liste modeli i etapow do testu i zakoncz")
    return p.parse_args()


def resolve_stages(stages_arg: str, tasks_dir: pathlib.Path):
    raw_items = [s.strip().lower() for s in stages_arg.split(",") if s.strip()]
    expanded = []
    for item in raw_items:
        if item == "all":
            expanded.extend(ALL_STAGES)
        elif item == "canitedit":
            expanded.extend(CANITEDIT_STAGES)
        else:
            expanded.append(item)

    # Deduplicate preserving order
    stages = []
    for s in expanded:
        if s not in stages:
            stages.append(s)

    if not stages:
        raise ValueError("Nie podano zadnych etapow (--stages).")

    task_specs = {}
    for s in stages:
        if s == "repo":
            continue
        tfile = tasks_dir / f"{s}.json"
        if not tfile.exists():
            avail = ", ".join(["repo", "canitedit", "all"] + sorted(p.stem for p in tasks_dir.glob("*.json")))
            raise FileNotFoundError(f"Nieznany etap '{s}' (brak pliku {tfile}). Dostepne: {avail}")
        task_specs[s] = json.loads(tfile.read_text(encoding="utf-8"))
    return stages, task_specs


def safe_filename(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "_", name)


def discover_models(args):
    cfg_path = pathlib.Path(args.config).expanduser()
    if not cfg_path.exists():
        raise FileNotFoundError(f"Brak pliku konfiguracji OpenCode: {cfg_path}")

    oc_data = json.loads(cfg_path.read_text(encoding="utf-8"))
    prov = oc_data.get("provider", {}).get(args.provider)
    if not prov:
        raise KeyError(f"Brak providera '{args.provider}' w {cfg_path}")

    omlx_models = {}
    if DEFAULT_OMLX_MODEL_SETTINGS.exists():
        try:
            omlx_models = json.loads(DEFAULT_OMLX_MODEL_SETTINGS.read_text(encoding="utf-8")).get("models", {})
        except Exception:
            omlx_models = {}

    only_terms = [t.strip().lower() for t in args.only.split(",") if t.strip()]
    skip_terms = [t.strip().lower() for t in args.skip.split(",") if t.strip()]

    selected = []
    skipped = []
    for mid, meta in prov.get("models", {}).items():
        oc_name = meta.get("name", "")
        ms_disp = (omlx_models.get(mid) or {}).get("display_name", "") or ""
        if "[HDD]" in mid or "[HDD]" in oc_name or "[HDD]" in ms_disp:
            skipped.append((mid, "HDD"))
            continue
        if args.skip_ocr and "ocr" in mid.lower():
            skipped.append((mid, "OCR (--skip-ocr)"))
            continue
        if only_terms and not any(t in mid.lower() for t in only_terms):
            skipped.append((mid, "poza --only"))
            continue
        if skip_terms and any(t in mid.lower() for t in skip_terms):
            skipped.append((mid, "--skip"))
            continue
        selected.append({"id": mid, "name": oc_name or mid})

    base_url = prov.get("options", {}).get("baseURL", "http://127.0.0.1:8000/v1")
    parsed = urllib.parse.urlparse(base_url)
    admin_base = f"{parsed.scheme}://{parsed.netloc}" if parsed.scheme and parsed.netloc else "http://127.0.0.1:8000"
    return selected, skipped, admin_base


def get_omlx_api_key():
    if DEFAULT_OMLX_SETTINGS.exists():
        try:
            data = json.loads(DEFAULT_OMLX_SETTINGS.read_text(encoding="utf-8"))
            key = data.get("auth", {}).get("api_key", "")
            if key:
                return key
        except Exception:
            pass
    return os.environ.get("OMLX_API_KEY", "")


def omlx_login(admin_base: str):
    key = get_omlx_api_key()
    if not key:
        return None
    body = json.dumps({"api_key": key, "remember": True}).encode("utf-8")
    req = urllib.request.Request(
        f"{admin_base}/admin/api/login",
        data=body,
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        cookie = resp.headers.get("Set-Cookie", "").split(";")[0]
    return cookie if "=" in cookie else None


def omlx_loaded_models(admin_base: str, cookie: str):
    req = urllib.request.Request(
        f"{admin_base}/admin/api/models",
        headers={"Cookie": cookie, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        data = json.load(resp)
    models = data.get("models", data if isinstance(data, list) else [])
    return [
        {
            "id": m.get("id") or m.get("model_id"),
            "pinned": bool(m.get("pinned") or m.get("is_pinned")),
            "loading": bool(m.get("is_loading")),
        }
        for m in models
        if isinstance(m, dict) and m.get("loaded")
    ]


def omlx_unload_all(admin_base: str):
    try:
        cookie = omlx_login(admin_base)
        if not cookie:
            print("  [WARN] Brak API key dla oMLX admin API — pomijam unload.")
            return
        loaded = omlx_loaded_models(admin_base, cookie)
        if not loaded:
            return
        for m in loaded:
            mid = m["id"]
            if m["pinned"]:
                print(f"  [INFO] Model {mid} ma is_pinned=true — pomijam unload.")
                continue
            req = urllib.request.Request(
                f"{admin_base}/admin/api/models/{urllib.parse.quote(mid, safe='')}/unload",
                data=b"{}",
                method="POST",
                headers={"Cookie": cookie, "Content-Type": "application/json"},
            )
            try:
                with urllib.request.urlopen(req, timeout=30) as resp:
                    print(f"  [UNLOAD] {mid} -> HTTP {resp.status}")
            except urllib.error.HTTPError as e:
                print(f"  [WARN] Unload {mid} -> HTTP {e.code}")

        # Czekaj az nieprzypiete modele zejda z RAM (max 30s)
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            rem = [m for m in omlx_loaded_models(admin_base, cookie) if not m["pinned"]]
            if not rem:
                break
            time.sleep(1.0)
    except Exception as e:
        print(f"  [WARN] Nie udalo sie polaczyc z oMLX admin API ({admin_base}): {e}")


def extract_final_text_from_log(run_log: pathlib.Path, model_id: str) -> str:
    """Fallback extractor when OpenCode DB does not store assistant text blocks."""
    if not run_log.exists():
        return ""
    raw = ANSI_RE.sub("", run_log.read_text(encoding="utf-8", errors="replace"))
    marker = f"> build · {model_id}"
    parts = raw.split(marker)
    if len(parts) < 2:
        return ""
    tail = parts[-1].strip()
    # Skip if last turn only contains tool call output or error lines
    lines = [
        ln for ln in tail.splitlines()
        if not ln.startswith(("→ ", "← ", "$ ", "✱ ", "✗ ", "! retrying"))
    ]
    return "\n".join(lines).strip()


def inspect_opencode_session(model_id: str, t_start_ms: int, workdir: str, run_log: pathlib.Path | None = None):
    info = {
        "session_id": None,
        "status": "unknown",
        "turns": 0,
        "tool_calls": 0,
        "repeated_tool_calls": 0,
        "tokens_input": 0,
        "tokens_output": 0,
        "tokens_reasoning": 0,
        "tokens_cache_read": 0,
        "final_text": "",
        "error": None,
    }
    if DEFAULT_OPENCODE_DB.exists():
        try:
            conn = sqlite3.connect(f"file:{DEFAULT_OPENCODE_DB}?mode=ro", uri=True)
            cur = conn.cursor()
            real_dir = os.path.realpath(workdir)
            rows = cur.execute(
                """
                SELECT id, directory, model, time_created, time_updated, idle_outcome,
                       tokens_input, tokens_output, tokens_reasoning, tokens_cache_read
                FROM session_v2
                WHERE time_created >= ?
                ORDER BY time_created DESC
                """,
                (t_start_ms - 5000,),
            ).fetchall()

            target = None
            for r in rows:
                if f'"id":"{model_id}"' in (r[2] or "") and os.path.realpath(r[1] or "") == real_dir:
                    target = r
                    break
            if not target:
                for r in rows:
                    if f'"id":"{model_id}"' in (r[2] or ""):
                        target = r
                        break

            if target:
                sid = target[0]
                info["session_id"] = sid
                info["status"] = target[5] or "unknown"
                info["tokens_input"] = target[6] or 0
                info["tokens_output"] = target[7] or 0
                info["tokens_reasoning"] = target[8] or 0
                info["tokens_cache_read"] = target[9] or 0

                msgs = cur.execute(
                    "SELECT type, data FROM session_message WHERE session_id=? ORDER BY seq",
                    (sid,),
                ).fetchall()
                seen_tools = set()
                last_texts = []
                for mtype, raw in msgs:
                    if mtype != "assistant":
                        continue
                    d = json.loads(raw)
                    info["turns"] += 1
                    if d.get("error"):
                        info["error"] = str(d.get("error"))[:200]
                    for item in d.get("content", []):
                        itype = item.get("type")
                        if itype == "tool":
                            info["tool_calls"] += 1
                            sig = json.dumps(item.get("state", {}).get("input", {}), sort_keys=True, ensure_ascii=False)
                            if sig in seen_tools:
                                info["repeated_tool_calls"] += 1
                            seen_tools.add(sig)
                        elif itype == "text" and item.get("text"):
                            last_texts.append(item.get("text"))
                if last_texts:
                    info["final_text"] = last_texts[-1]
            conn.close()
        except Exception as e:
            info["error"] = f"db_err: {e}"

    if not info["final_text"] and run_log is not None:
        info["final_text"] = extract_final_text_from_log(run_log, model_id)
    return info


def parse_omlx_log_slice(start_offset: int, model_id: str):
    metrics = {
        "max_prompt": 0,
        "completions": 0,
        "out_tokens": 0,
        "avg_tps": None,
        "min_tps": None,
        "max_tps": None,
        "avg_ttft_s": None,
        "mtp_accept_pct": None,
        "mtp_tok_per_cycle": None,
        "freed_gb": None,
        "errors": [],
    }
    if not DEFAULT_OMLX_LOG.exists():
        return metrics

    with open(DEFAULT_OMLX_LOG, "rb") as f:
        f.seek(0, os.SEEK_END)
        end_pos = f.tell()
        if end_pos < start_offset:
            # Log rotated (e.g. across midnight)
            start_offset = 0
        if end_pos <= start_offset:
            return metrics
        f.seek(start_offset)
        text = f.read(end_pos - start_offset).decode("utf-8", errors="replace")

    tps_vals = []
    ttft_vals = []
    accept_vals = []
    tpc_vals = []

    re_cc = re.compile(
        r"Chat completion: model=([^\s,]+), (\d+) tokens in [\d.]+s \(([\d.]+) tok/s\), prompt: (\d+).*?(?:stream_visible_ttft=([\d.]+)s)?"
    )
    re_mtp = re.compile(r"MTP\[\d+\] .*?tok/cycle=([\d.]+)\s+accept=\d+/\d+\s+\(([\d.]+)%\)")
    re_unload = re.compile(r"Unloaded model: ([^\s,]+), freed=([\d.]+)GB")

    for line in text.splitlines():
        if "GET /v1/models → 401" in line:
            continue
        m_cc = re_cc.search(line)
        if m_cc and m_cc.group(1) == model_id:
            metrics["completions"] += 1
            metrics["out_tokens"] += int(m_cc.group(2))
            tps_vals.append(float(m_cc.group(3)))
            metrics["max_prompt"] = max(metrics["max_prompt"], int(m_cc.group(4)))
            if m_cc.group(5):
                ttft_vals.append(float(m_cc.group(5)))
            continue
        m_mtp = re_mtp.search(line)
        if m_mtp:
            tpc_vals.append(float(m_mtp.group(1)))
            accept_vals.append(float(m_mtp.group(2)))
            continue
        m_un = re_unload.search(line)
        if m_un and m_un.group(1) == model_id:
            metrics["freed_gb"] = float(m_un.group(2))
            continue
        if " ERROR " in line or "out of memory" in line.lower() or "Prefill interrupted" in line:
            metrics["errors"].append(line[-180:])

    if tps_vals:
        metrics["avg_tps"] = round(sum(tps_vals) / len(tps_vals), 1)
        metrics["min_tps"] = round(min(tps_vals), 1)
        metrics["max_tps"] = round(max(tps_vals), 1)
    if ttft_vals:
        metrics["avg_ttft_s"] = round(sum(ttft_vals) / len(ttft_vals), 2)
    if accept_vals:
        metrics["mtp_accept_pct"] = round(sum(accept_vals) / len(accept_vals), 1)
    if tpc_vals:
        metrics["mtp_tok_per_cycle"] = round(sum(tpc_vals) / len(tpc_vals), 2)
    return metrics


def run_opencode_cmd(cmd: list, cwd: str, env: dict, run_log: pathlib.Path, timeout_s: int):
    timed_out = False
    rc = -1
    with open(run_log, "w", encoding="utf-8") as lf:
        proc = subprocess.Popen(
            cmd,
            cwd=cwd,
            env=env,
            stdout=lf,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        try:
            rc = proc.wait(timeout=timeout_s)
        except subprocess.TimeoutExpired:
            timed_out = True
            print(f"    [TIMEOUT] Przekroczono {timeout_s}s — przerywam proces OpenCode...")
            try:
                os.killpg(proc.pid, signal.SIGTERM)
                proc.wait(timeout=5)
            except Exception:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except Exception:
                    pass
    return rc, timed_out


def run_repo_stage(model_id: str, args, out_dir: pathlib.Path):
    log_offset = DEFAULT_OMLX_LOG.stat().st_size if DEFAULT_OMLX_LOG.exists() else 0
    t_start_ms = int(time.time() * 1000)
    t0 = time.monotonic()

    model_spec = f"{args.provider}/{model_id}" + (f"#{args.variant}" if args.variant else "")
    cmd = ["opencode", "--standalone", "run", "-m", model_spec, "--auto", "--title", f"bench:repo:{model_id}"]
    if args.archive:
        cmd.append("--archived")
    cmd.append(args.prompt)

    safe_id = safe_filename(model_id)
    run_log = out_dir / "logs" / (f"{safe_id}.log" if args.stages == "repo" else f"{safe_id}__repo.log")
    work_dir = os.path.realpath(args.dir)
    rc, timed_out = run_opencode_cmd(cmd, work_dir, {**os.environ, "PWD": work_dir}, run_log, args.timeout)
    elapsed_s = round(time.monotonic() - t0, 1)
    time.sleep(1.0)

    oc_info = inspect_opencode_session(model_id, t_start_ms, work_dir, run_log=run_log)
    om_info = parse_omlx_log_slice(log_offset, model_id)

    if timed_out:
        outcome = "TIMEOUT"
    elif oc_info["status"] == "succeeded" and rc == 0:
        outcome = "PASS"
    elif rc == 0 and oc_info["final_text"]:
        outcome = "PASS"
    else:
        outcome = f"FAIL(rc={rc},{oc_info['status']})"

    return {
        "stage": "repo",
        "source": "local:repo",
        "outcome": outcome,
        "passed": outcome == "PASS",
        "rc": rc,
        "timed_out": timed_out,
        "elapsed_s": elapsed_s,
        "test_err": "",
        "file_changed": None,
        "opencode": oc_info,
        "omlx": om_info,
        "log_file": str(run_log),
    }


def run_canitedit_stage(model_id: str, stage: str, spec: dict, args, out_dir: pathlib.Path):
    safe_id = safe_filename(model_id)
    run_log = out_dir / "logs" / f"{safe_id}__{stage}.log"
    sol_archive = out_dir / "solutions" / f"{safe_id}__{stage}.py"
    sol_archive.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="work_") as td:
        tdir = pathlib.Path(td).resolve()
        subprocess.run(["git", "init", "-q"], cwd=str(tdir), check=True)
        sol_path = tdir / "solution.py"
        sol_path.write_text(spec["before"] + "\n", encoding="utf-8")

        prompt = (
            f"Edit `solution.py` in the current working directory (`{sol_path}`) to satisfy the following requirement:\n\n"
            f"{spec['instruction']}\n\n"
            "Rules:\n"
            "- Read and modify `solution.py` in place; keep existing public class/function names and signatures compatible unless the requirement says otherwise.\n"
            "- Use only the Python standard library.\n"
            "- Work strictly offline: do NOT use web search, web fetch, curl, pip install, or any external network/dataset lookups.\n"
            "- You may run quick local sanity checks with `python3`, then finish concisely once `solution.py` is updated.\n"
        )

        log_offset = DEFAULT_OMLX_LOG.stat().st_size if DEFAULT_OMLX_LOG.exists() else 0
        t_start_ms = int(time.time() * 1000)
        t0 = time.monotonic()

        model_spec = f"{args.provider}/{model_id}" + (f"#{args.variant}" if args.variant else "")
        cmd = [
            "opencode",
            "--standalone",
            "run",
            "-m",
            model_spec,
            "--auto",
            "--title",
            f"task:{model_id}",
        ]
        if args.archive:
            cmd.append("--archived")
        cmd.append(prompt)

        rc, timed_out = run_opencode_cmd(cmd, str(tdir), {**os.environ, "PWD": str(tdir)}, run_log, args.timeout)
        elapsed_s = round(time.monotonic() - t0, 1)
        time.sleep(0.8)

        edited_code = sol_path.read_text(encoding="utf-8")
        sol_archive.write_text(edited_code, encoding="utf-8")
        file_changed = edited_code.strip() != spec["before"].strip()

        # Obiektywna weryfikacja na ukrytych testach z nuprl/CanItEdit
        eval_file = tdir / "_eval_hidden_tests.py"
        eval_file.write_text(edited_code + "\n\n" + spec["tests"] + "\n", encoding="utf-8")
        try:
            ev = subprocess.run(
                ["python3", str(eval_file)],
                cwd=str(tdir),
                capture_output=True,
                text=True,
                timeout=20,
            )
            tests_passed = ev.returncode == 0
            test_err = ev.stderr.strip().splitlines()[-1] if ev.stderr.strip() else ""
        except subprocess.TimeoutExpired:
            tests_passed = False
            test_err = "TEST_TIMEOUT"

        oc_info = inspect_opencode_session(model_id, t_start_ms, str(tdir), run_log=run_log)
        om_info = parse_omlx_log_slice(log_offset, model_id)

    if timed_out:
        outcome = "TIMEOUT"
    elif tests_passed:
        outcome = "PASS"
    else:
        outcome = "FAIL"

    return {
        "stage": stage,
        "source": f"{spec.get('source', 'hf://nuprl/CanItEdit')}:{spec.get('full_name', stage)}",
        "outcome": outcome,
        "passed": tests_passed and not timed_out,
        "rc": rc,
        "timed_out": timed_out,
        "elapsed_s": elapsed_s,
        "test_err": test_err,
        "file_changed": file_changed,
        "opencode": oc_info,
        "omlx": om_info,
        "log_file": str(run_log),
        "solution_file": str(sol_archive),
    }


def write_summary(out_dir: pathlib.Path, args, stages: list, results: list):
    lines = [
        "# Benchmark OpenCode x oMLX (`omlx_bench.sh`)",
        "",
        f"- **Data:** `{datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')}`",
        f"- **Etapy:** `{', '.join(stages)}`",
        f"- **Katalog (`repo`):** `{os.path.realpath(args.dir)}`",
        f"- **Timeout na etap:** `{args.timeout}s` | **Wariant:** `{args.variant or 'domyslny'}`",
        "",
    ]

    if stages == ["repo"]:
        # Klasyczna tabela 1-etapowa (100% wsteczna kompatybilnosc)
        lines.extend([
            "| # | Model | Status | Czas | Tury | Tools (powt.) | Max prompt | Avg tok/s | Avg TTFT | MTP accept | RAM freed | Dług. odp. |",
            "|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
        ])
        for idx, r in enumerate(results, 1):
            st = r["stages"]["repo"]
            om = st["omlx"]
            oc = st["opencode"]
            tps_s = f"{om['avg_tps']}" if om["avg_tps"] is not None else "-"
            ttft_s = f"{om['avg_ttft_s']}s" if om["avg_ttft_s"] is not None else "-"
            mtp_s = f"{om['mtp_accept_pct']}% ({om['mtp_tok_per_cycle']})" if om["mtp_accept_pct"] is not None else "-"
            ram_gb = r.get("freed_gb") if r.get("freed_gb") is not None else om.get("freed_gb")
            ram_s = f"{ram_gb} GB" if ram_gb is not None else "-"
            max_p = om["max_prompt"] or oc["tokens_input"] or 0
            turns = oc["turns"] or om["completions"]
            lines.append(
                f"| {idx} | `{r['model']}` | **{st['outcome']}** | {st['elapsed_s']}s | {turns} | "
                f"{oc['tool_calls']} ({oc['repeated_tool_calls']}) | {max_p} | {tps_s} | {ttft_s} | {mtp_s} | {ram_s} | {len(oc['final_text'])} zn. |"
            )
    else:
        # Macierz wieloetapowa
        stage_headers = " | ".join(f"`{s}`" for s in stages)
        stage_align = " | ".join(":---:" for _ in stages)
        lines.extend([
            "## Macierz wyników",
            "",
            f"| # | Model | Wynik | {stage_headers} | Czas łączny | Avg tok/s | MTP accept | RAM freed |",
            f"|---:|---|:---:| {stage_align} |---:|---:|---:|---:|",
        ])
        for idx, r in enumerate(results, 1):
            passed_cnt = sum(1 for s in stages if r["stages"][s]["passed"])
            score = f"**{passed_cnt}/{len(stages)}**"
            cells = []
            for s in stages:
                st = r["stages"][s]
                icon = "PASS" if st["passed"] else st["outcome"]
                cells.append(f"**{icon}** ({st['elapsed_s']}s)")
            tps_s = f"{r['avg_tps']}" if r.get("avg_tps") is not None else "-"
            mtp_s = f"{r['mtp_accept_pct']}% ({r['mtp_tok_per_cycle']})" if r.get("mtp_accept_pct") is not None else "-"
            ram_s = f"{r['freed_gb']} GB" if r.get("freed_gb") is not None else "-"
            lines.append(
                f"| {idx} | `{r['model']}` | {score} | {' | '.join(cells)} | {r['total_elapsed_s']}s | {tps_s} | {mtp_s} | {ram_s} |"
            )

        lines.extend([
            "",
            "## Szczegóły etapów",
            "",
            "| Model | Etap | Status | Czas | Tury | Out tok. | Max prompt | Avg tok/s | MTP accept | Błąd testu |",
            "|---|---|---|---:|---:|---:|---:|---:|---:|---|",
        ])
        for r in results:
            for s in stages:
                st = r["stages"][s]
                om = st["omlx"]
                oc = st["opencode"]
                turns = om["completions"] or oc["turns"]
                tps_s = f"{om['avg_tps']}" if om["avg_tps"] is not None else "-"
                mtp_s = f"{om['mtp_accept_pct']}% ({om['mtp_tok_per_cycle']})" if om["mtp_accept_pct"] is not None else "-"
                err_s = f"`{st['test_err'][:60]}`" if st.get("test_err") else "-"
                lines.append(
                    f"| `{r['model']}` | `{s}` | **{st['outcome']}** | {st['elapsed_s']}s | {turns} | "
                    f"{om['out_tokens']} | {om['max_prompt']} | {tps_s} | {mtp_s} | {err_s} |"
                )

    lines.append("")
    (out_dir / "SUMMARY.md").write_text("\n".join(lines), encoding="utf-8")


def run_model_suite(idx: int, total: int, model_id: str, stages: list, task_specs: dict, args, out_dir: pathlib.Path, admin_base: str):
    print(f"\n[{idx}/{total}] === Testuje: {model_id} (etapy: {', '.join(stages)}) ===", flush=True)
    if not args.no_unload:
        omlx_unload_all(admin_base)

    model_log_offset = DEFAULT_OMLX_LOG.stat().st_size if DEFAULT_OMLX_LOG.exists() else 0
    stage_results = {}
    t_model_start = time.monotonic()

    for s_idx, stage in enumerate(stages, 1):
        print(f"  [{s_idx}/{len(stages)}] Etap: {stage} ...", flush=True)
        if stage == "repo":
            st = run_repo_stage(model_id, args, out_dir)
        else:
            st = run_canitedit_stage(model_id, stage, task_specs[stage], args, out_dir)
        stage_results[stage] = st
        om = st["omlx"]
        oc = st["opencode"]
        turns = om["completions"] or oc["turns"]
        extra = f" err={st['test_err']}" if st.get("test_err") else (f" odp={len(oc['final_text'])} zn." if stage == "repo" else "")
        print(
            f"    -> {st['outcome']} w {st['elapsed_s']}s | tury={turns} "
            f"max_prompt={om['max_prompt']} avg_tps={om['avg_tps']} mtp={om['mtp_accept_pct']}%{extra}",
            flush=True,
        )

    # Wyładuj model raz po zakonczeniu wszystkich jego etapow i zlap freed_gb
    unload_offset = DEFAULT_OMLX_LOG.stat().st_size if DEFAULT_OMLX_LOG.exists() else 0
    if not args.no_unload:
        omlx_unload_all(admin_base)
        time.sleep(0.5)

    unload_slice = parse_omlx_log_slice(unload_offset, model_id)
    whole_slice = parse_omlx_log_slice(model_log_offset, model_id)
    freed_gb = unload_slice.get("freed_gb") or whole_slice.get("freed_gb")
    total_elapsed = round(time.monotonic() - t_model_start, 1)

    # Zapisz raport per model
    safe_id = safe_filename(model_id)
    resp_file = out_dir / "responses" / f"{safe_id}.md"
    passed_cnt = sum(1 for s in stages if stage_results[s]["passed"])
    resp_md = [
        f"# {model_id}",
        "",
        f"- **Wynik:** `{passed_cnt}/{len(stages)} PASS` | **Czas łączny:** `{total_elapsed}s` | **RAM freed:** `{freed_gb} GB`",
        f"- **oMLX (cały przebieg):** avg_tps=`{whole_slice['avg_tps']}`, mtp=`{whole_slice['mtp_accept_pct']}% ({whole_slice['mtp_tok_per_cycle']})`",
        "",
    ]
    for stage in stages:
        st = stage_results[stage]
        om = st["omlx"]
        oc = st["opencode"]
        resp_md.extend([
            f"## Etap: `{stage}` — **{st['outcome']}** ({st['elapsed_s']}s)",
            "",
            f"- **Źródło:** `{st['source']}` | **Tury:** `{om['completions'] or oc['turns']}` | **Avg tok/s:** `{om['avg_tps']}` | **MTP:** `{om['mtp_accept_pct']}% ({om['mtp_tok_per_cycle']})`",
        ])
        if st.get("test_err"):
            resp_md.append(f"- **Błąd ukrytych testów:** `{st['test_err']}`")
        if st.get("solution_file"):
            resp_md.append(f"- **Zmodyfikowany kod:** `{st['solution_file']}` (zmieniony: `{st['file_changed']}`)")
        if stage == "repo":
            resp_md.extend(["", oc["final_text"] or "*(brak odpowiedzi tekstowej — sprawdź log uruchomienia)*"])
        if oc.get("error") or om.get("errors"):
            resp_md.extend(["", "```", str(oc.get("error") or ""), *om.get("errors", []), "```"])
        resp_md.append("")
    resp_file.write_text("\n".join(resp_md), encoding="utf-8")

    return {
        "model": model_id,
        "stages": stage_results,
        "passed_count": passed_cnt,
        "total_stages": len(stages),
        "total_elapsed_s": total_elapsed,
        "avg_tps": whole_slice.get("avg_tps"),
        "mtp_accept_pct": whole_slice.get("mtp_accept_pct"),
        "mtp_tok_per_cycle": whole_slice.get("mtp_tok_per_cycle"),
        "freed_gb": freed_gb,
    }


def main():
    args = parse_args()
    stages, task_specs = resolve_stages(args.stages, pathlib.Path(args.tasks_dir).expanduser())
    selected, skipped, admin_base = discover_models(args)

    print(f"Konfiguracja OpenCode: {args.config}")
    print(f"Etapy ({len(stages)}):             {', '.join(stages)}")
    if "repo" in stages:
        print(f"Katalog ('repo'):     {os.path.realpath(args.dir)}")
        print(f"Prompt ('repo'):      {args.prompt!r}")
    if any(s != "repo" for s in stages):
        print(f"Zadania CanItEdit:    {pathlib.Path(args.tasks_dir).expanduser()}")
    print(f"oMLX Admin API:       {admin_base}")
    print(f"Wybrane modele ({len(selected)}):")
    for i, m in enumerate(selected, 1):
        print(f"  {i:2d}. {m['id']}")
    if skipped:
        print(f"Pominięte modele ({len(skipped)}):")
        for mid, reason in skipped:
            print(f"   -  {mid} [{reason}]")

    if args.dry_run:
        return 0
    if not selected:
        print("Brak modeli do przetestowania.")
        return 1

    run_id = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    out_dir = pathlib.Path(args.out_dir) if args.out_dir else (pathlib.Path(args.dir) / "bench_results" / run_id)
    (out_dir / "logs").mkdir(parents=True, exist_ok=True)
    (out_dir / "responses").mkdir(parents=True, exist_ok=True)
    print(f"\nWyniki beda zapisywane na biezaco w: {out_dir}")

    results = []
    jsonl_path = out_dir / "results.jsonl"
    for i, m in enumerate(selected, 1):
        res = run_model_suite(i, len(selected), m["id"], stages, task_specs, args, out_dir, admin_base)
        results.append(res)
        with open(jsonl_path, "a", encoding="utf-8") as jf:
            jf.write(json.dumps(res, ensure_ascii=False) + "\n")
        write_summary(out_dir, args, stages, results)

    print(f"\nZakonczono! Podsumowanie: {out_dir / 'SUMMARY.md'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY
