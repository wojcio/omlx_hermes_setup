#!/usr/bin/env python3
"""Daily security audit of projects in ~/Desktop/Devel.

Scans every top-level project directory for:
  - hardcoded secrets (passwords, API keys, tokens, URLs with creds, JWTs)
  - .env files (secrets present? git-ignored?)
  - private key / cert files (permissions, committed to git?)
  - git remotes with embedded credentials
  - world/group-readable sensitive files
Writes a Polish report to audit_bezpieczenstwa.md in the Devel root.
READ-ONLY w.r.t. project files (only writes the report).
"""
import os
import re
import stat
import subprocess
import sys
import json
import hashlib
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

DEVEL = "/Users/wojcio/Desktop/Devel"
REPORT = os.path.join(DEVEL, "audit_bezpieczenstwa.md")

SKIP_DIRS = {".git", "node_modules", "__pycache__", ".venv", "venv", "env",
             "dist", "build", ".pytest_cache", ".mypy_cache", "site-packages",
             ".tox", "target", ".idea", ".vscode", "egg-info"}
TEXT_EXT = {".py", ".sh", ".js", ".ts", ".jsx", ".tsx", ".json", ".yaml", ".yml",
            ".toml", ".ini", ".cfg", ".conf", ".env", ".txt", ".md", ".xml",
            ".properties", ".service", ".plist", ".jinja", ".j2", ".tpl",
            ".html", ".css", ".rb", ".go", ".rs", ".java", ".kt", ".swift",
            ".gradle", ".sql", ".cfg", ".gitignore", ".dockerfile", "dockerfile",
            ".camel", ".sxml", ".jmx", ".kts"}
MAX_FILE_SIZE = 500_000
MAX_FILES_PER_PROJECT = 30_000
MAX_FINDINGS_PER_PROJECT = 25

SECRET_PATTERNS = [
    ("hasło", re.compile(r'(?i)\b(?:password|passwd|pwd|haslo)\b\s*[:=]\s*[\'"]([^\'"\n]{3,})[\'"]')),
    ("sekret/klucz API", re.compile(r'(?i)\b(?:api[_-]?key|apikey|access[_-]?token|auth[_-]?token|secret[_-]?key|client[_-]?secret|private[_-]?token|app[_-]?secret)\b\s*[:=]\s*[\'"]([^\'"\n]{6,})[\'"]')),
    ("AWS access key", re.compile(r'\b(AKIA[0-9A-Z]{16})\b')),
    ("GitHub token", re.compile(r'\b(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b')),
    ("OpenAI/HF-style token", re.compile(r'\b(sk-[A-Za-z0-9\-_]{20,}|hf_[A-Za-z0-9]{20,})\b')),
    ("Slack token", re.compile(r'\b(xox[baprs]-[A-Za-z0-9\-]{10,})\b')),
    ("URL z loginem:hasłem", re.compile(r'\b([a-z][a-z0-9+.\-]*://[^/\s:@\'"]{1,64}:[^/\s:@\'"]{3,}@[^\s\'"]+)')),
    ("JWT", re.compile(r'\b(eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{5,})\b')),
]

PLACEHOLDER_RE = re.compile(
    r'(?i)^(your[_\-]|twoj|tu[_\-]?wpisz|zmien|wstaw|xxx+|changeme|change_me|'
    r'placeholder|example|dummy|todo|<.*|\{\{.*|\$\{.*|os\.environ|os\.getenv|'
    r'process\.env|none|null|true|false|sk\.\.\.|hf\.\.\.)|^\*+$|^\.+$|^[x\-_\.]{3,}$')

# Values that are enum/type names rather than real secrets (e.g. API_KEY="***")
ENUM_LIKE = {"api_key", "apikey", "password", "passwd", "secret", "token", "key",
             "haslo", "basic", "bearer", "none", "null", "true", "false"}

KEY_FILE_EXTS = {".pem", ".key", ".p12", ".pfx", ".p8", ".jks", ".keystore"}
KEY_FILE_NAMES = {"id_rsa", "id_ed25519", "id_ecdsa", "id_dsa"}


def mask(value: str) -> str:
    v = value.strip()
    if len(v) <= 8:
        return v[:2] + "***"
    return v[:6] + "…" + v[-2:] + f" (len={len(v)})"


def is_placeholder(value: str) -> bool:
    return bool(PLACEHOLDER_RE.search(value.strip()))


def git(args, cwd):
    try:
        r = subprocess.run(["git"] + args, cwd=cwd, capture_output=True, text=True, timeout=30)
        return r.stdout if r.returncode == 0 else ""
    except Exception:
        return ""


GH_CACHE = {}


def parse_remote_url(url):
    """Parse a git remote URL -> (host, owner, repo) or None."""
    url = (url or "").strip()
    m = re.match(r'^(?:https?|ssh)://(?:[^@/\s]+@)?([^:/\s]+)[:/](.+?)(?:\.git)?/?$', url)
    if not m:
        m = re.match(r'^[^@/\s]+@([^:\s]+):(.+?)(?:\.git)?/?$', url)
    if not m:
        return None
    host, path = m.group(1).lower(), m.group(2)
    parts = [x for x in path.split("/") if x]
    if host == "github.com" and len(parts) >= 2:
        return host, parts[-2], parts[-1]
    if host == "github.com":
        return None  # user page, not a repo
    return host, None, None


def gh_visibility(owner, repo):
    """Resolve GitHub repo visibility via gh CLI (cached per owner/repo)."""
    key = owner + "/" + repo
    if key in GH_CACHE:
        return GH_CACHE[key]
    vis = "UNKNOWN"
    try:
        r = subprocess.run(["gh", "repo", "view", key, "--json", "visibility"],
                           capture_output=True, text=True, timeout=25)
        if r.returncode == 0:
            vis = str(json.loads(r.stdout).get("visibility", "UNKNOWN")).upper()
        else:
            r2 = subprocess.run(["curl", "-sS", "-m", "10", "-o", "/dev/null", "-w", "%{http_code}",
                                 "https://api.github.com/repos/" + key],
                                capture_output=True, text=True, timeout=15)
            code = (r2.stdout or "").strip()
            if code == "200":
                vis = "PUBLIC"
            elif code == "404":
                vis = "PRIVATE?"  # private or nonexistent (unauthenticated view)
    except Exception:
        vis = "UNKNOWN"
    GH_CACHE[key] = vis
    return vis


def vis_label(vis):
    if vis == "PRIVATE":
        return "\U0001f512 prywatne"
    if vis == "PRIVATE?":
        return "\U0001f512? (404/nie istnieje)"
    if vis == "PUBLIC":
        return "\U0001f30d publiczne"
    if vis is None:
        return "\u2014 brak remote"
    if isinstance(vis, str) and vis.startswith("INNY:"):
        return "\u2753 " + vis[5:]
    return "\u2753 nieznane"


def scan_text_file(path, rel, findings, seen):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            lines = f.readlines()
    except Exception:
        return
    for i, line in enumerate(lines, 1):
        if len(line) > 500:
            line = line[:500]
        for label, pat in SECRET_PATTERNS:
            for m in pat.finditer(line):
                value = m.group(1) if pat.groups else m.group(0)
                if is_placeholder(value) or value.strip().lower() in ENUM_LIKE:
                    continue
                key = hashlib.md5(value.encode()).hexdigest()  # dedupe by value only
                if key in seen:
                    continue
                seen.add(key)
                findings.append((label, value, f"{rel}:{i}"))
                if len(findings) >= MAX_FINDINGS_PER_PROJECT:
                    return


def audit_project(name, path, vis=None):
    """Returns dict with findings for one project."""
    res = {"name": name, "high": [], "med": [], "info": [], "is_git": False, "vis": vis}
    tracked = set()
    res["is_git"] = os.path.isdir(os.path.join(path, ".git"))
    if res["is_git"]:
        out = git(["ls-files"], path)
        tracked = set(out.splitlines())

    # 1) secret scan over working tree
    seen = set()
    findings = []
    n_files = 0
    for root, dirs, files in os.walk(path):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not d.endswith(".egg-info")]
        for fn in files:
            n_files += 1
            if n_files > MAX_FILES_PER_PROJECT or len(findings) >= MAX_FINDINGS_PER_PROJECT:
                break
            ext = os.path.splitext(fn)[1].lower()
            is_env = fn.startswith(".env")
            if ext not in TEXT_EXT and not is_env and fn != "Dockerfile":
                continue
            fp = os.path.join(root, fn)
            try:
                if os.path.getsize(fp) > MAX_FILE_SIZE:
                    continue
            except OSError:
                continue
            rel = os.path.relpath(fp, path)
            scan_text_file(fp, rel, findings, seen)
        if n_files > MAX_FILES_PER_PROJECT or len(findings) >= MAX_FINDINGS_PER_PROJECT:
            break

    for label, value, loc in findings:
        fpath = loc.split(":")[0]
        committed = fpath in tracked
        if vis == "PRIVATE":
            res["info"].append(f"{label}: `{mask(value)}` — {loc}"
                               + (" (commitowane \u2014 repo PRYWATNE \U0001f512)" if committed else " (nie commitowane)"))
            continue
        sev_high = label in ("hasło", "URL z loginem:hasłem") or committed
        note = ""
        if committed:
            note = " **[commitowany do gita]**" + (" \U0001f30d repo PUBLICZNE" if vis == "PUBLIC" else "")
        res["high" if sev_high else "med"].append(f"{label}: `{mask(value)}` — {loc}" + note)

    # 2) .env files (*.example/*.template/*.sample are meant to be committed — skipped)
    for root, dirs, files in os.walk(path):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for fn in files:
            if not fn.startswith(".env"):
                continue
            if any(fn.endswith(s) for s in (".example", ".template", ".sample", ".dist")):
                continue
            fp = os.path.join(root, fn)
            rel = os.path.relpath(fp, path)
            try:
                content = open(fp, encoding="utf-8", errors="ignore").read()
            except Exception:
                continue
            kv = []
            for l in content.splitlines():
                m = re.match(r'^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$', l)
                if not m:
                    continue
                k, v = m.group(1), m.group(2).strip().strip('"').strip("'")
                if not v or is_placeholder(v) or v.lower() in ENUM_LIKE:
                    continue
                if re.search(r'(?i)(host|port|url|uri|ip|addr|path|dir|name|debug|timeout|retr(y|ies)|model|version|mode|level|interval)$', k) \
                        and "user" not in k.lower():
                    continue
                if re.match(r'^[\d.]+$', v) or v in ("localhost", "0.0.0.0", "127.0.0.1"):
                    continue
                kv.append(f"{k}={v}")
            ignored = False
            if res["is_git"]:
                ignored = subprocess.run(["git", "check-ignore", "-q", rel], cwd=path,
                                         capture_output=True).returncode == 0
            if kv:
                k0, v0 = kv[0].split("=", 1)
                n = len(kv)
                plural = "sekretem" if n == 1 else "sekretami"
                msg = f"`{fn}` z {n} " + plural + f" (np. `{k0}={mask(v0)}`)"
                if res["is_git"] and not ignored:
                    if vis == "PRIVATE":
                        msg += " — nie w .gitignore, ale repo PRYWATNE \U0001f512"
                        res["info"].append(msg + f" — {rel}")
                    else:
                        msg += " — **NIE jest w .gitignore (ryzyko commita)**" + (" \U0001f30d repo PUBLICZNE" if vis == "PUBLIC" else "")
                        res["high"].append(msg + f" — {rel}")
                else:
                    note = " (git-ignored ✓)" if res["is_git"] else ""
                    res["info"].append(msg + note + f" — {rel}")

    # 3) private key / cert files
    for root, dirs, files in os.walk(path):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for fn in files:
            ext = os.path.splitext(fn)[1].lower()
            if ext not in KEY_FILE_EXTS and fn not in KEY_FILE_NAMES:
                continue
            fp = os.path.join(root, fn)
            rel = os.path.relpath(fp, path)
            try:
                mode = os.stat(fp).st_mode
            except OSError:
                continue
            if fn.endswith(".pub") or ext in (".csr",):
                continue
            problems = []
            world = bool(mode & stat.S_IROTH)
            committed_key = res["is_git"] and rel in tracked
            if world:
                problems.append("czytelny globalnie (brak 600)")
            if committed_key:
                tag = " \U0001f512 repo PRYWATNE" if vis == "PRIVATE" else (" \U0001f30d repo PUBLICZNE" if vis == "PUBLIC" else "")
                problems.append("**commitowany do gita**" + tag)
            if problems:
                if committed_key and vis == "PRIVATE" and not world:
                    sev = "info"
                elif committed_key:
                    sev = "high"
                else:
                    sev = "med"
                res[sev].append(f"Klucz/certyfikat {rel} — " + ", ".join(problems))

    # 4) git remote with credentials
    if res["is_git"]:
        remotes = git(["remote", "-v"], path)
        for line in remotes.splitlines():
            m = re.search(r'://([^/\s:@]+):([^@\s]+)@', line)
            if m:
                res["high"].append(f"Remote git zawiera login:hasło — `{m.group(1)}:{mask(m.group(2))}` ({line.split()[0]} → {line.split()[1] if len(line.split())>1 else '?'})")
        # committed secrets summary already flagged per-finding via `tracked`

    # 5) world-writable dirs / odd perms on top-level files
    try:
        for entry in os.listdir(path):
            fp = os.path.join(path, entry)
            if os.path.isfile(fp):
                mode = os.stat(fp).st_mode
                if mode & stat.S_IWOTH:
                    res["med"].append(f"plik zapisywalny przez wszystkich: `{entry}`")
    except OSError:
        pass

    return res


def main():
    entries = sorted(os.listdir(DEVEL))
    projects = [e for e in entries
                if os.path.isdir(os.path.join(DEVEL, e)) and not e.startswith(".")
                and e != "__pycache__"]
    # resolve GitHub visibility (gh CLI) in parallel, cached per owner/repo
    vis_map = {}
    remotes = {}
    for p in projects:
        full = os.path.join(DEVEL, p)
        if not os.path.isdir(os.path.join(full, ".git")):
            continue
        url = git(["remote", "get-url", "origin"], full).strip()
        if not url:
            lines = git(["remote", "-v"], full).splitlines()
            if lines and len(lines[0].split()) > 1:
                url = lines[0].split()[1]
        remotes[p] = url
    unique_repos = set()
    for url in remotes.values():
        parsed = parse_remote_url(url) if url else None
        if parsed and parsed[0] == "github.com" and parsed[1]:
            unique_repos.add((parsed[1], parsed[2]))
    if unique_repos:
        with ThreadPoolExecutor(max_workers=8) as ex:
            list(ex.map(lambda t: gh_visibility(*t), unique_repos))
    for p, url in remotes.items():
        parsed = parse_remote_url(url) if url else None
        if not url:
            vis_map[p] = None
        elif parsed is None or not parsed[1]:
            vis_map[p] = "UNKNOWN"
        elif parsed[0] != "github.com":
            vis_map[p] = "INNY:" + parsed[0]
        else:
            vis_map[p] = GH_CACHE.get(parsed[1] + "/" + parsed[2], "UNKNOWN")

    results = []
    for p in projects:
        full = os.path.join(DEVEL, p)
        try:
            results.append(audit_project(p, full, vis_map.get(p)))
        except Exception as ex:
            results.append({"name": p, "high": [f"BŁĄD skanu: {ex}"], "med": [], "info": []})

    now = datetime.now().strftime("%Y-%m-%d %H:%M")
    lines = ["# Audyt bezpieczeństwa — ~/Desktop/Devel", "",
             f"**Data:** {now}  ",
             f"**Zakres:** {len(results)} projektów (główne katalogi w ~/Desktop/Devel)  ",
             "**Metoda:** skan sekretów w kodzie, `.env`, klucze prywatne, uprawnienia, gitignore, remote z hasłem + widoczność repozytoriów GitHub (`gh`). Sekrety w PRYWATNYCH repozytoriach to informacja \U0001f512, nie ostrzeżenie.", "",
             "## Podsumowanie", "",
             "| Projekt | Repo | 🔴 Krytyczne | 🟡 Uwagi | ℹ️ Info |",
             "|---|---|---|---|---|"]
    for r in results:
        lines.append(f"| {r['name']} | {vis_label(r.get('vis'))} | {len(r['high'])} | {len(r['med'])} | {len(r['info'])} |")
    lines += ["", "## Szczegóły", ""]
    for r in results:
        if not (r["high"] or r["med"]):
            continue
        lines.append(f"### {r['name']}")
        for f in r["high"]:
            lines.append(f"- 🔴 {f}")
        for f in r["med"][:10]:
            lines.append(f"- 🟡 {f}")
        if len(r["med"]) > 10:
            lines.append(f"- 🟡 … i {len(r['med'])-10} więcej")
        for f in r["info"][:5]:
            lines.append(f"- ℹ️ {f}")
        lines.append("")

    clean = [r["name"] for r in results if not (r["high"] or r["med"])]
    lines += ["## Projekty bez uwag krytycznych", "", ", ".join(clean) if clean else "—", ""]
    lines += ["---", "*Generowane automatycznie: `~/.hermes/profiles/research/scripts/audit_devel_security.py` (cron codziennie 22:00).*", ""]

    with open(REPORT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    total_h = sum(len(r["high"]) for r in results)
    print(f"OK: report written to {REPORT}")
    print(f"projects={len(results)} high={total_h}")


if __name__ == "__main__":
    main()