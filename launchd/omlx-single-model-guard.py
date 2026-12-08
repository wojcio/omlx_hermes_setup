#!/usr/bin/env python3
"""
oMLX single-model guard & 7-day SSD cache TTL pruner.

1. Single-model RAM guard (every 180s via launchd):
   Enforces "at most ONE model loaded in memory at a time" on the local oMLX
   server. Idle TTL (settings.json idle_timeout_seconds) handles the common
   case; this watchdog is the hard guarantee: if N>1 models are loaded, it
   unloads the least-recently-used ones (pinned and still-loading models are
   skipped) until exactly one remains.

2. SSD cache TTL pruner (every 6h, TTL = 7 days):
   Removes stale oMLX paged SSD cache blocks (~/.omlx/cache/[0-9a-f]/,
   vision_features/, _boundary_snapshots/, response-state/) whose
   max(mtime, atime) is older than 7 days, skipping temporary/in-flight files.
   oMLX paged_ssd_cache.load_block() handles missing files safely as cache
   misses and removes them from its in-memory index.
   Stale ~/.omlx/cache/splash/<model-dir> directories older than 7 days are
   removed whole ONLY when no splash-m1 process is running.

CLI flags (optional, for manual testing):
   --prune-cache-dry-run   Preview SSD cache files/dirs older than 7 days.
   --prune-cache-now       Force SSD cache prune immediately (ignores 6h stamp).

Installed as launchd agent: ~/Library/LaunchAgents/com.hermes.omlx-single-model-guard.plist
"""
import datetime
import json
import os
import shutil
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE = "http://127.0.0.1:8000"
SETTINGS = os.path.expanduser("~/.omlx/settings.json")
LOG = os.path.expanduser("~/.omlx/logs/single-model-guard.log")
CACHE_DIR = os.path.expanduser("~/.omlx/cache")
PRUNE_STAMP = os.path.expanduser("~/.omlx/logs/.ssd-cache-prune-ts")

CACHE_TTL_DAYS = 7
CACHE_TTL_SECONDS = CACHE_TTL_DAYS * 86400
CACHE_PRUNE_INTERVAL_SECONDS = 6 * 3600
OMLX_CACHE_SUBDIRS = tuple("0123456789abcdef") + (
    "vision_features",
    "_boundary_snapshots",
    "response-state",
)


def log(msg):
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    line = "%s %s\n" % (datetime.datetime.now().isoformat(timespec="seconds"), msg)
    with open(LOG, "a") as f:
        f.write(line)


def api_key():
    with open(SETTINGS) as f:
        return json.load(f)["auth"]["api_key"]


def login():
    """POST /admin/api/login with the API key; return the session cookie."""
    body = json.dumps({"api_key": api_key(), "remember": True}).encode()
    req = urllib.request.Request(
        BASE + "/admin/api/login",
        data=body,
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        cookie = r.headers.get("Set-Cookie", "").split(";")[0]
    if "=" not in cookie:
        raise RuntimeError("login returned no session cookie")
    return cookie  # "omlx_admin_session=<token>"


def loaded_models(cookie):
    req = urllib.request.Request(
        BASE + "/admin/api/models",
        headers={"Cookie": cookie, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        data = json.load(r)
    models = data.get("models", data if isinstance(data, list) else [])
    out = []
    for m in models:
        if not isinstance(m, dict) or not m.get("loaded"):
            continue
        out.append({
            "id": m.get("id") or m.get("model_id"),
            "pinned": bool(m.get("pinned") or m.get("is_pinned")),
            "loading": bool(m.get("is_loading")),
            "last_access": m.get("last_access") or 0,
        })
    return out


def unload(model_id, cookie):
    req = urllib.request.Request(
        BASE + "/admin/api/models/%s/unload" % urllib.parse.quote(model_id),
        data=b"{}",
        method="POST",
        headers={"Cookie": cookie, "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read()[:200].decode(errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:200].decode(errors="replace")


def guard_single_model():
    try:
        cookie = login()
        loaded = loaded_models(cookie)
    except Exception as e:
        log("ERROR contacting oMLX: %r" % (e,))
        return  # server down / restarting — do nothing

    # Models still loading count toward the reload in flight — the guard
    # must not fight it: keep the loading one as the survivor.
    real = [m for m in loaded if not m["loading"]]
    loading = [m for m in loaded if m["loading"]]

    if len(loaded) <= 1:
        return  # single-model invariant already holds

    # Survivor = most recent last_access among non-loading; a loading model
    # always wins (someone just asked for it).
    if loading:
        keep = loading[0]
    else:
        keep = max(real, key=lambda m: m["last_access"])

    log("GUARD: %d models loaded, keeping %s" % (len(loaded), keep["id"]))
    for m in loaded:
        if m is keep:
            continue
        if m["pinned"]:
            log("SKIP pinned model %s (unpin it in oMLX UI to allow eviction)" % m["id"])
            continue
        if m["loading"]:
            continue  # never interrupt a load
        status, body = unload(m["id"], cookie)
        log("UNLOAD %s -> HTTP %s %s" % (m["id"], status, body.strip()))


def _is_temp_name(name):
    return (
        "_tmp_" in name
        or name.endswith(".tmp")
        or name.endswith(".lock")
        or name.endswith(".part")
        or name.startswith(".")
    )


def _splash_running():
    try:
        r = subprocess.run(
            ["pgrep", "-f", "splash-m1"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        return r.returncode == 0
    except Exception:
        return True  # fail-safe: assume running if pgrep fails


def _prune_due(now):
    try:
        last = float(open(PRUNE_STAMP).read().strip())
        return (now - last) >= CACHE_PRUNE_INTERVAL_SECONDS
    except Exception:
        return True


def _write_prune_stamp(now):
    os.makedirs(os.path.dirname(PRUNE_STAMP), exist_ok=True)
    tmp = PRUNE_STAMP + ".tmp"
    with open(tmp, "w") as f:
        f.write("%.3f\n" % now)
    os.replace(tmp, PRUNE_STAMP)


def prune_ssd_cache(force=False, dry_run=False):
    if not os.path.isdir(CACHE_DIR):
        return None

    now = time.time()
    if not force and not dry_run and not _prune_due(now):
        return None

    cutoff = now - CACHE_TTL_SECONDS
    removed_files = 0
    removed_bytes = 0
    removed_splash_dirs = 0
    removed_splash_bytes = 0
    splash_skipped_active = False

    # 1. oMLX paged SSD cache shards (0..f) & auxiliary cache directories
    for sub in OMLX_CACHE_SUBDIRS:
        sub_path = os.path.join(CACHE_DIR, sub)
        if not os.path.isdir(sub_path):
            continue
        for dp, _, fns in os.walk(sub_path):
            for fn in fns:
                if _is_temp_name(fn):
                    continue
                fp = os.path.join(dp, fn)
                try:
                    st = os.lstat(fp)
                except OSError:
                    continue
                if not stat.S_ISREG(st.st_mode):
                    continue
                last_used = max(st.st_mtime, st.st_atime)
                if last_used >= cutoff:
                    continue
                if dry_run:
                    removed_files += 1
                    removed_bytes += st.st_size
                else:
                    try:
                        os.unlink(fp)
                        removed_files += 1
                        removed_bytes += st.st_size
                    except FileNotFoundError:
                        pass
                    except OSError as e:
                        log("CACHE_PRUNE warn unlink %s: %r" % (fp, e))

    # 2. Splash SSD cache directories (only removed whole when splash-m1 is idle)
    splash_root = os.path.join(CACHE_DIR, "splash")
    if os.path.isdir(splash_root):
        if _splash_running():
            splash_skipped_active = True
        else:
            for entry in os.listdir(splash_root):
                if entry.startswith("."):
                    continue
                ep = os.path.join(splash_root, entry)
                if not os.path.isdir(ep) or os.path.islink(ep):
                    continue
                newest = 0.0
                dir_bytes = 0
                try:
                    newest = os.lstat(ep).st_mtime
                    for dp, _, fns in os.walk(ep):
                        for fn in fns:
                            fp = os.path.join(dp, fn)
                            try:
                                st = os.lstat(fp)
                            except OSError:
                                continue
                            if stat.S_ISREG(st.st_mode):
                                dir_bytes += st.st_size
                                newest = max(newest, st.st_mtime, st.st_atime)
                except OSError:
                    continue
                if newest < cutoff:
                    if dry_run:
                        removed_splash_dirs += 1
                        removed_splash_bytes += dir_bytes
                    else:
                        try:
                            shutil.rmtree(ep)
                            removed_splash_dirs += 1
                            removed_splash_bytes += dir_bytes
                        except OSError as e:
                            log("CACHE_PRUNE warn rmtree %s: %r" % (ep, e))

    summary = (
        "CACHE_PRUNE%s: ttl=%dd | omlx_files=%d (%.2f GB) | splash_dirs=%d (%.2f GB)%s"
        % (
            " [DRY-RUN]" if dry_run else "",
            CACHE_TTL_DAYS,
            removed_files,
            removed_bytes / 1e9,
            removed_splash_dirs,
            removed_splash_bytes / 1e9,
            " [splash active - skipped]" if splash_skipped_active else "",
        )
    )
    if dry_run:
        print(summary)
    else:
        _write_prune_stamp(now)
        if removed_files > 0 or removed_splash_dirs > 0 or force:
            log(summary)
            if force:
                print(summary)
    return summary


def main():
    args = set(sys.argv[1:])
    if "--prune-cache-dry-run" in args:
        prune_ssd_cache(force=True, dry_run=True)
        return 0
    if "--prune-cache-now" in args:
        prune_ssd_cache(force=True, dry_run=False)
        return 0

    guard_single_model()
    try:
        prune_ssd_cache(force=False, dry_run=False)
    except Exception as e:
        log("CACHE_PRUNE ERROR: %r" % (e,))
    return 0


if __name__ == "__main__":
    sys.exit(main())
