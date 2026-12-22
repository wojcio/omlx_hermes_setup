#!/usr/bin/env python3
"""
oMLX single-model guard, heavy-model RAM guard & 7-day SSD cache TTL pruner.

1. Single-model RAM guard (every 15s via launchd):
   Enforces "at most ONE model loaded in memory at a time" on the local oMLX
   server. Idle TTL (settings.json idle_timeout_seconds) handles the common
   case; this watchdog is the hard guarantee: if N>1 models are loaded, it
   unloads the least-recently-used ones (pinned and still-loading models are
   skipped) until exactly one remains.

2. Heavy-model RAM guard (>= 155 GiB, e.g. GLM-5.3-Flash / DeepSeek-V4 /
   MiniMax-M3 / ERNIE-5.5):
   When any non-helper model >= 155 GiB is loaded or currently loading:
   - Releases & stops Splash (:8001, SplashControl + splash-m1) to free ~26 GB.
   - Gracefully quits non-allowlisted user GUI apps via SIGTERM (no AppleEvents
     TCC prompts), keeping only:
       Tailscale, Wispr Flow, Caffeine, LuLu, Maccy, BetterDisplay, Stats,
       Rectangle, oMLX, Wave, iTerm2, Ghostty, Terminal + macOS core UI.
   - Once the heavy model is unloaded from oMLX, automatically relaunches
     /Applications/Splash.app in background (only if it was running before).

3. SplashControl self-healing guard:
   Protects port 8001, splashPath (/opt/homebrew/bin/splash-m1), allowedHost,
   and loop-adapters symlinks from factory resets during SplashControl updates.

4. SSD cache TTL pruner (every 6h, TTL = 7 days):
   Removes stale oMLX paged SSD cache blocks (~/.omlx/cache/[0-9a-f]/,
   vision_features/, _boundary_snapshots/, response-state/) whose
   max(mtime, atime) is older than 7 days, skipping temporary/in-flight files.
   Stale ~/.omlx/cache/splash/<model-dir> directories older than 7 days are
   removed whole ONLY when no splash-m1 process is running.

CLI flags (optional, for manual testing):
   --heavy-guard-dry-run   Preview allowlist / WOULD_QUIT decisions for current apps.
   --heavy-guard-simulate  Same as dry-run, simulating an active >=155 GiB model.
   --prune-cache-dry-run   Preview SSD cache files/dirs older than 7 days.
   --prune-cache-now       Force SSD cache prune immediately (ignores 6h stamp).
   --check-splash-guard    Verify/heal SplashControl GUI config (port 8001 + splash-m1 + loop-adapters).

Installed as launchd agent: ~/Library/LaunchAgents/com.hermes.omlx-single-model-guard.plist
"""
import datetime
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE = "http://127.0.0.1:8000"
SPLASH_BASE = "http://127.0.0.1:8001"
SETTINGS = os.path.expanduser("~/.omlx/settings.json")
LOG = os.path.expanduser("~/.omlx/logs/single-model-guard.log")
CACHE_DIR = os.path.expanduser("~/.omlx/cache")
PRUNE_STAMP = os.path.expanduser("~/.omlx/logs/.ssd-cache-prune-ts")
HEAVY_STATE_FILE = os.path.expanduser("~/.omlx/logs/.heavy-guard-state.json")

CACHE_TTL_DAYS = 7
CACHE_TTL_SECONDS = CACHE_TTL_DAYS * 86400
CACHE_PRUNE_INTERVAL_SECONDS = 6 * 3600
OMLX_CACHE_SUBDIRS = tuple("0123456789abcdef") + (
    "vision_features",
    "_boundary_snapshots",
    "response-state",
)

# Heavy-model RAM guard threshold: 155 GiB catches GLM-5.3 (182 GiB),
# DeepSeek-V4 (163 GiB), MiniMax-M3 (163 GiB), ERNIE-5.5 (162 GiB) while
# leaving Qwen3.8-Flash-Next-oQ6e (148 GiB) and smaller models untouched.
HEAVY_MODEL_MIN_BYTES = 155 * (1024 ** 3)

# Explicit keep-list of bundle IDs (user utilities + oMLX + terminals + macOS core)
HEAVY_KEEP_BUNDLE_IDS = {
    # User utilities
    "io.tailscale.ipn.macsys",
    "com.electron.wispr-flow",
    "net.domzilla.caffeine",
    "com.objective-see.lulu.app",
    "org.p0deje.Maccy",
    "pro.betterdisplay.BetterDisplay",
    "eu.exelban.Stats",
    "com.knollsoft.Rectangle",
    # Local LLM server & terminals
    "app.omlx",
    "dev.commandline.waveterm",
    "com.googlecode.iterm2",
    "com.mitchellh.ghostty",
    "com.apple.Terminal",
    # Essential macOS core UI
    "com.apple.finder",
    "com.apple.dock",
    "com.apple.loginwindow",
    "com.apple.SystemUIServer",
    "com.apple.ControlCenter",
    "com.apple.WindowManager",
    "com.apple.notificationcenterui",
    "com.apple.Spotlight",
    "com.apple.UserNotificationCenter",
    "com.apple.SecurityAgent",
    "com.apple.CoreServicesUIAgent",
    "com.apple.AirPlayUIAgent",
    "com.apple.TextInputMenuAgent",
    "com.apple.TextInputSwitcher",
    "com.apple.universalaccesscontrol",
    "com.apple.ScreenSaver.Engine",
}

HEAVY_KEEP_BUNDLE_PREFIXES = (
    "io.tailscale.",
    "com.electron.wispr-flow.",
    "com.objective-see.lulu",
    "app.omlx.",
    "dev.commandline.waveterm.",
    "com.googlecode.iterm2.",
)

# Outermost .app bundle basenames (lowercased) always protected (covers nested helpers)
HEAVY_KEEP_APP_NAMES = {
    "tailscale.app",
    "wispr flow.app",
    "caffeine.app",
    "lulu.app",
    "maccy.app",
    "betterdisplay.app",
    "stats.app",
    "rectangle.app",
    "omlx.app",
    "wave.app",
    "iterm.app",
    "iterm2.app",
    "ghostty.app",
    "terminal.app",
    "finder.app",
}

SPLASH_BUNDLE_ID = "com.vlewin.splash-control"
SPLASH_APP_PATH = "/Applications/Splash.app"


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


def fetch_models(cookie):
    req = urllib.request.Request(
        BASE + "/admin/api/models",
        headers={"Cookie": cookie, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        data = json.load(r)
    models = data.get("models", data if isinstance(data, list) else [])
    out = []
    for m in models:
        if not isinstance(m, dict):
            continue
        out.append({
            "id": m.get("id") or m.get("model_id"),
            "loaded": bool(m.get("loaded")),
            "pinned": bool(m.get("pinned") or m.get("is_pinned")),
            "loading": bool(m.get("is_loading")),
            "last_access": m.get("last_access") or 0,
            "estimated_size": int(m.get("estimated_size") or 0),
            "actual_size": int(m.get("actual_size") or 0),
            "is_helper": bool(m.get("is_helper") or m.get("is_dflash_draft")),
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


def guard_single_model(models, cookie):
    loaded = [m for m in models if (m["loaded"] or m["loading"]) and not m["is_helper"]]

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


def _outermost_app(path):
    """Return outermost *.app bundle path from a full bundle/executable path, or ''."""
    if not path:
        return ""
    m = re.match(r"^(.*?\.app)(?:/|$)", path)
    return m.group(1) if m else ""


def _list_running_apps():
    """Enumerate macOS application processes via lsappinfo (no AppleEvents/TCC)."""
    try:
        out = subprocess.check_output(["/usr/bin/lsappinfo", "list"], text=True, timeout=5)
    except Exception as e:
        log("HEAVY_GUARD lsappinfo error: %r" % (e,))
        return []

    apps = []
    blocks = re.split(r"\n(?=\s*\d+\)\s+\")", out)
    for b in blocks:
        m_name = re.search(r'\d+\)\s+"([^"]+)"', b)
        m_pid = re.search(r"pid\s*=\s*(\d+)", b)
        if not (m_name and m_pid):
            continue
        m_bid = re.search(r'bundleID="([^"]+)"', b)
        m_type = re.search(r'type="([^"]+)"', b)
        m_path = re.search(r'bundle path="([^"]+)"', b)
        path = m_path.group(1) if m_path else ""
        apps.append({
            "pid": int(m_pid.group(1)),
            "name": m_name.group(1),
            "bundle_id": m_bid.group(1) if m_bid else "",
            "type": m_type.group(1) if m_type else "",
            "path": path,
            "outer_app": _outermost_app(path),
        })
    return apps


def _classify_running_apps(apps):
    """Classify each app into (action, reason): KEEP, QUIT_SPLASH, or QUIT."""
    # Track which top-level .app bundles are directly running so we don't
    # send redundant SIGTERM to nested helpers whose parent .app is being quit.
    top_level_running = {
        a["path"].rstrip("/")
        for a in apps
        if a["path"].rstrip("/").endswith(".app")
        and a["path"].rstrip("/") == a["outer_app"].rstrip("/")
        and a["type"] in ("Foreground", "UIElement")
    }

    results = []
    for a in apps:
        bid = a["bundle_id"]
        path = a["path"].rstrip("/")
        outer = a["outer_app"].rstrip("/")
        outer_base = os.path.basename(outer).lower() if outer else ""
        atype = a["type"]

        # 1. Never touch BackgroundOnly daemons, .appex extensions, or non-.app binaries
        if atype == "BackgroundOnly":
            results.append((a, "KEEP", "background-only"))
            continue
        if path.endswith(".appex") or not outer:
            results.append((a, "KEEP", "non-app/extension"))
            continue

        # 2. SplashControl handled explicitly first by stop_splash()
        if bid == SPLASH_BUNDLE_ID or outer == SPLASH_APP_PATH:
            results.append((a, "QUIT_SPLASH", "splash-server"))
            continue

        # 3. Explicit allowlist (bundle ID, prefix, or outermost .app basename)
        if (
            bid in HEAVY_KEEP_BUNDLE_IDS
            or any(bid.startswith(p) for p in HEAVY_KEEP_BUNDLE_PREFIXES)
            or outer_base in HEAVY_KEEP_APP_NAMES
        ):
            results.append((a, "KEEP", "allowlist"))
            continue

        # 4. Under /System/, /usr/, /Library/: protect all UIElement/system agents,
        #    but DO quit user-facing Foreground apps (Safari, Mail, Photos, Preview, etc.).
        is_system_loc = (
            path.startswith("/System/")
            or path.startswith("/usr/")
            or path.startswith("/Library/")
        )
        if is_system_loc:
            if atype == "Foreground":
                results.append((a, "QUIT", "system-foreground-app"))
            else:
                results.append((a, "KEEP", "system-ui-agent"))
            continue

        # 5. Nested helper inside a non-allowlisted .app: skip if parent .app is running
        if path != outer and outer in top_level_running:
            results.append((a, "KEEP", "child-of-quitting-parent"))
            continue

        results.append((a, "QUIT", "non-allowlisted"))

    return results


def _splash_pids():
    """Return PIDs for SplashControl GUI and Splash-M1 backend processes."""
    pids = []
    for pattern, exact in (
        ("SplashControl", True),
        (r"Splash-M1/.*/(engine/splash|server\.server)", False),
    ):
        cmd = ["pgrep", "-x", pattern] if exact else ["pgrep", "-f", pattern]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode == 0:
            for line in r.stdout.splitlines():
                line = line.strip()
                if line.isdigit():
                    pids.append(int(line))
    return sorted(set(pids))


def _stop_splash(dry_run=False):
    """Release Splash weights and cleanly stop SplashControl + splash-m1."""
    pids = _splash_pids()
    if not pids:
        return False, "already stopped"

    if dry_run:
        return True, "would release /v1/memory/release and stop PIDs %s" % pids

    # 1. Ask splash-m1 to drop Metal weights cleanly if idle
    release_note = "no-http"
    try:
        req = urllib.request.Request(
            SPLASH_BASE + "/v1/memory/release",
            data=b"{}",
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=3) as r:
            release_note = "HTTP %s" % r.status
    except urllib.error.HTTPError as e:
        release_note = "HTTP %s" % e.code
    except Exception:
        pass

    # 2. Gracefully quit SplashControl (which normally stops its child splash-m1)
    subprocess.run(["pkill", "-TERM", "-x", "SplashControl"], capture_output=True)

    # 3. Wait briefly, then terminate any remaining splash-m1 engine/server processes
    for _ in range(6):
        time.sleep(0.5)
        if not _splash_pids():
            return True, "stopped cleanly (release=%s)" % release_note

    remaining = _splash_pids()
    for pid in remaining:
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        except OSError:
            pass
    time.sleep(1.0)
    leftover = _splash_pids()
    return True, "stopped (release=%s, leftover_pids=%s)" % (release_note, leftover)


def _read_heavy_state():
    try:
        with open(HEAVY_STATE_FILE) as f:
            return json.load(f)
    except Exception:
        return {}


def _write_heavy_state(state):
    os.makedirs(os.path.dirname(HEAVY_STATE_FILE), exist_ok=True)
    tmp = HEAVY_STATE_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=2)
        f.write("\n")
    os.replace(tmp, HEAVY_STATE_FILE)


def find_active_heavy_models(models):
    heavy = []
    for m in models:
        if m["is_helper"]:
            continue
        if not (m["loaded"] or m["loading"]):
            continue
        size = max(m["actual_size"], m["estimated_size"])
        if size >= HEAVY_MODEL_MIN_BYTES:
            heavy.append((m, size))
    return heavy


def guard_heavy_model(models, dry_run=False, simulate=False):
    """
    When a >= 155 GiB model is loaded/loading in oMLX:
      - Unload & stop Splash (:8001)
      - Quit all non-allowlisted user GUI apps
    When the heavy model is later unloaded:
      - Automatically restore /Applications/Splash.app (if it was running before).
    Returns True if heavy-model mode is currently active.
    """
    heavy = find_active_heavy_models(models) if models is not None else []
    if simulate and not heavy:
        heavy = [({"id": "GLM-5.3-Flash-oQ4e-mtp [SIMULATED]", "loaded": True, "loading": False}, 182 * 1024 ** 3)]

    state = _read_heavy_state()

    if heavy:
        top_model, top_bytes = max(heavy, key=lambda x: x[1])
        model_id = top_model["id"]
        gib = top_bytes / (1024 ** 3)
        entering = not state.get("active")

        apps = _list_running_apps()
        classified = _classify_running_apps(apps)
        to_quit = [a for a, act, _ in classified if act == "QUIT"]
        splash_running = bool(_splash_pids())

        if dry_run or simulate:
            print(
                "HEAVY_GUARD [DRY-RUN]: active=%s (%.2f GiB, threshold=%.0f GiB)"
                % (model_id, gib, HEAVY_MODEL_MIN_BYTES / (1024 ** 3))
            )
            _, splash_msg = _stop_splash(dry_run=True)
            print("  Splash (:8001): %s" % splash_msg)
            print("  Apps classified:")
            for a, act, reason in classified:
                if act == "KEEP" and reason in ("background-only", "non-app/extension", "system-ui-agent"):
                    continue
                print(
                    "    %-11s pid=%-6d %-24s %-38s (%s)"
                    % (act, a["pid"], a["name"][:24], a["bundle_id"][:38], reason)
                )
            return True

        # Live execution
        splash_action = None
        if splash_running:
            _, splash_action = _stop_splash(dry_run=False)

        quit_names = []
        for a in to_quit:
            try:
                os.kill(a["pid"], signal.SIGTERM)
                quit_names.append("%s(pid=%d)" % (a["name"], a["pid"]))
            except ProcessLookupError:
                pass
            except OSError as e:
                log("HEAVY_GUARD warn SIGTERM %s(%d): %r" % (a["name"], a["pid"], e))

        # Preserve splash_was_running=True across ticks of the same heavy session
        splash_was_running = bool(state.get("splash_was_running")) or splash_running
        new_state = {
            "active": True,
            "model_id": model_id,
            "size_gib": round(gib, 2),
            "entered_at": state.get("entered_at") or time.time(),
            "splash_was_running": splash_was_running,
        }
        _write_heavy_state(new_state)

        if entering or splash_action or quit_names:
            log(
                "HEAVY_GUARD ACTIVE: model=%s (%.2f GiB) | splash=%s | quit_apps=[%s]"
                % (
                    model_id,
                    gib,
                    splash_action or "already stopped",
                    ", ".join(quit_names) if quit_names else "none",
                )
            )
        return True

    # No heavy model currently loaded/loading
    if dry_run:
        apps = _list_running_apps()
        classified = _classify_running_apps(apps)
        print(
            "HEAVY_GUARD [DRY-RUN]: NO heavy model active (threshold=%.0f GiB, state_active=%s)"
            % (HEAVY_MODEL_MIN_BYTES / (1024 ** 3), bool(state.get("active")))
        )
        print("  If a >=155 GiB model loads, decisions for current apps would be:")
        for a, act, reason in classified:
            if act == "KEEP" and reason in ("background-only", "non-app/extension", "system-ui-agent"):
                continue
            print(
                "    %-11s pid=%-6d %-24s %-38s (%s)"
                % (act, a["pid"], a["name"][:24], a["bundle_id"][:38], reason)
            )
        return False

    if state.get("active"):
        restored = False
        if state.get("splash_was_running") and not _splash_pids() and os.path.isdir(SPLASH_APP_PATH):
            subprocess.run(["open", "-g", "-a", SPLASH_APP_PATH], capture_output=True)
            restored = True
        log(
            "HEAVY_GUARD CLEARED: model=%s unloaded | splash_restored=%s"
            % (state.get("model_id", "?"), restored)
        )
        _write_heavy_state({
            "active": False,
            "last_model_id": state.get("model_id"),
            "cleared_at": time.time(),
            "splash_restored": restored,
        })

    return False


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


SPLASH_CTRL_DIR = os.path.expanduser("~/Library/Application Support/SplashControl")
SPLASH_CTRL_CFG = os.path.join(SPLASH_CTRL_DIR, "splash-control-config.json")
SPLASH_CTRL_GOLDEN = os.path.join(SPLASH_CTRL_DIR, "splash-control-config.golden.json")
SPLASH_M1_BIN = "/opt/homebrew/bin/splash-m1"
SPLASH_LOOP_SRC = os.path.expanduser("~/.lmstudio/models/sliderforthewin/Looped-Qwen4-35B-A3B/mlx")


def guard_splash_control_config(verbose=False, heavy_active=False):
    """Self-heal SplashControl GUI config if an update resets it to port 8000 / drops splashPath or loop-adapters.
    Leaves user GUI edits completely untouched whenever port != 8000 and splashPath is set."""
    if not os.path.isdir(SPLASH_CTRL_DIR):
        return

    healed = []
    # 1. Ensure loop-adapters symlinks exist (SplashControl updates can wipe the folder)
    la_dir = os.path.join(SPLASH_CTRL_DIR, "loop-adapters")
    if os.path.isdir(SPLASH_LOOP_SRC):
        os.makedirs(la_dir, exist_ok=True)
        for alias, sub in (("qwen4-t3", "default_t3"), ("qwen4-t2", "default_t2")):
            src = os.path.join(SPLASH_LOOP_SRC, sub)
            dst = os.path.join(la_dir, alias)
            if os.path.isdir(src) and not os.path.exists(dst):
                if os.path.islink(dst):
                    os.unlink(dst)
                os.symlink(src, dst)
                healed.append(f"symlink:{alias}")

    # 2. Check splash-control-config.json for factory reset (port==8000 or missing splashPath)
    if not os.path.isfile(SPLASH_CTRL_CFG):
        return
    try:
        with open(SPLASH_CTRL_CFG) as f:
            cfg = json.load(f)
    except Exception as e:
        log("SPLASH_GUARD read error: %r" % (e,))
        return

    needs_heal = (cfg.get("port") == 8000) or (not cfg.get("splashPath"))
    if needs_heal:
        golden = {}
        if os.path.isfile(SPLASH_CTRL_GOLDEN):
            try:
                with open(SPLASH_CTRL_GOLDEN) as f:
                    golden = json.load(f)
            except Exception:
                golden = {}

        # Stop SplashControl before rewriting so it doesn't flush stale defaults back over disk
        was_running = subprocess.run(["pgrep", "-x", "SplashControl"], capture_output=True).returncode == 0
        if was_running:
            subprocess.run(["pkill", "-TERM", "-x", "SplashControl"], capture_output=True)
            time.sleep(1.5)

        t3_path = os.path.join(la_dir, "qwen4-t3")
        protected = {
            "port": golden.get("port", 8001),
            "splashPath": golden.get("splashPath", SPLASH_M1_BIN),
            "model": golden.get("model", "dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"),
            "servedModelName": golden.get("servedModelName", "default"),
            "announceServedName": golden.get("announceServedName", False),
            "maxContext": golden.get("maxContext", "1M"),
            "maxMemory": golden.get("maxMemory", "80G"),
            "maxCacheDisk": golden.get("maxCacheDisk", "16G"),
            "kvFormat": golden.get("kvFormat", "int8"),
            "strictThinking": golden.get("strictThinking", True),
            "loopAdapterEnabled": golden.get("loopAdapterEnabled", os.path.exists(t3_path)),
            "loopAdapter": golden.get("loopAdapter", t3_path),
            "extraArgs": golden.get("extraArgs", "--offline"),
        }
        if golden.get("allowedHost"):
            protected["allowedHost"] = golden["allowedHost"]
        cfg.update(protected)
        if golden.get("profilesByModel"):
            cfg.setdefault("profilesByModel", {}).update(golden["profilesByModel"])

        with open(SPLASH_CTRL_CFG, "w") as f:
            json.dump(cfg, f, indent=2)
            f.write("\n")
        healed.append("config(port=8001,splash-m1,loop-t3)")

        if was_running and not heavy_active:
            subprocess.run(["open", "-g", "-a", SPLASH_APP_PATH], capture_output=True)

    if healed:
        msg = "SPLASH_GUARD healed: " + ", ".join(healed)
        log(msg)
        if verbose:
            print(msg)
    elif verbose:
        print(
            f"SPLASH_GUARD OK (port={cfg.get('port')}, splashPath={cfg.get('splashPath')}, "
            f"loop={cfg.get('loopAdapterEnabled')}, allowedHost={cfg.get('allowedHost') or 'none'})"
        )


def main():
    args = set(sys.argv[1:])
    if "--prune-cache-dry-run" in args:
        prune_ssd_cache(force=True, dry_run=True)
        return 0
    if "--prune-cache-now" in args:
        prune_ssd_cache(force=True, dry_run=False)
        return 0
    if "--check-splash-guard" in args:
        guard_splash_control_config(verbose=True)
        return 0
    if "--heavy-guard-dry-run" in args or "--heavy-guard-simulate" in args:
        models = None
        try:
            cookie = login()
            models = fetch_models(cookie)
        except Exception as e:
            print("WARN contacting oMLX: %r" % (e,))
        guard_heavy_model(
            models,
            dry_run=True,
            simulate=("--heavy-guard-simulate" in args),
        )
        return 0

    heavy_active = False
    try:
        cookie = login()
        models = fetch_models(cookie)
    except Exception as e:
        log("ERROR contacting oMLX: %r" % (e,))
        models = None
        cookie = None

    if models is not None:
        # 1. Heavy-model guard runs FIRST so Splash & apps free RAM immediately
        #    while a >=155 GiB model is loading.
        try:
            heavy_active = guard_heavy_model(models, dry_run=False)
        except Exception as e:
            log("HEAVY_GUARD ERROR: %r" % (e,))

        # 2. Enforce at-most-one model loaded in oMLX
        try:
            guard_single_model(models, cookie)
        except Exception as e:
            log("GUARD ERROR: %r" % (e,))

    try:
        guard_splash_control_config(verbose=False, heavy_active=heavy_active)
    except Exception as e:
        log("SPLASH_GUARD ERROR: %r" % (e,))
    try:
        prune_ssd_cache(force=False, dry_run=False)
    except Exception as e:
        log("CACHE_PRUNE ERROR: %r" % (e,))
    return 0


if __name__ == "__main__":
    sys.exit(main())
