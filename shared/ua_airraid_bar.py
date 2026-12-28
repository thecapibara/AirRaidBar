#!/usr/bin/env python3
"""Shared polling/streaming bar runner for UA Air Raid Alert (AirRaidBar).

Supports Polybar, Eww, Ironbar, ashell, and Waybar using Python stdlib only.
Reuses ua_airraid_helper.py and ua_airraid_popup.py.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import pathlib
import signal
import subprocess
import sys
import threading
import time
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent

DEFAULT_CONFIG: dict[str, Any] = {
    "region_id": "31",
    "poll_interval": 15,
    "show_duration": False,
    "notify": True,
    "critical_red": True,
    "sound": True,
    "sound_red": "",
    "sound_yellow": "",
    "sound_clear": "",
}

COLORS = {
    "clear": "#22c55e",
    "yellow": "#eab308",
    "red": "#ef4444",
    "offline": "#9ca3af",
}

STATE_LABELS = {
    "clear": "Немає тривоги",
    "yellow": "Жовтий рівень тривоги",
    "red": "Червоний рівень тривоги",
    "offline": "Немає зв'язку",
}


def config_path() -> pathlib.Path:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return pathlib.Path(base) / "ua-airraid" / "config.json"


def cache_dir() -> pathlib.Path:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return pathlib.Path(base) / "ua-airraid"


def watchers_dir() -> pathlib.Path:
    return cache_dir() / "watchers"


def load_config() -> dict[str, Any]:
    cfg = dict(DEFAULT_CONFIG)
    p = config_path()
    try:
        if p.is_file():
            data = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                cfg.update(data)
    except Exception:
        pass
    return cfg


def save_config(cfg: dict[str, Any]) -> None:
    p = config_path()
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(p)


def sync_region_override_to_config(cfg: dict[str, Any]) -> dict[str, Any]:
    ov_path = cache_dir() / "region_override.json"
    try:
        if ov_path.is_file():
            ov = json.loads(ov_path.read_text(encoding="utf-8"))
            rid = str(ov.get("regionId") or "").strip() if isinstance(ov, dict) else ""
            if rid and rid != str(cfg.get("region_id", "")).strip():
                cfg["region_id"] = rid
                save_config(cfg)
    except Exception:
        pass
    return cfg


def find_script(name: str) -> pathlib.Path:
    for candidate in (
        SCRIPT_DIR / name,
        SCRIPT_DIR.parent / "noctalia-scripted" / name,
        SCRIPT_DIR.parent / "shared" / name,
    ):
        if candidate.is_file():
            return candidate
    return SCRIPT_DIR / name


def find_data_dir() -> pathlib.Path:
    for candidate in (SCRIPT_DIR, SCRIPT_DIR.parent / "shared"):
        if (candidate / "regions_snapshot.json").is_file():
            return candidate
    return SCRIPT_DIR


def unescape_kv(val: str) -> str:
    return val.replace("\\n", "\n").replace("\\r", "\r")


def parse_kv(stdout: str) -> dict[str, str]:
    result: dict[str, str] = {}
    for line in stdout.splitlines():
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        result[k.strip()] = unescape_kv(v)
    return result


def helper_common_args(cfg: dict[str, Any], data_dir: pathlib.Path) -> list[str]:
    return [
        "--region-id", str(cfg.get("region_id", "31")),
        "--data-dir", str(data_dir),
        "--critical-red", "1" if cfg.get("critical_red", True) else "0",
        "--sound-red", str(cfg.get("sound_red", "")),
        "--sound-yellow", str(cfg.get("sound_yellow", "")),
        "--sound-clear", str(cfg.get("sound_clear", "")),
    ]


def run_poll(cfg: dict[str, Any], force_summary: bool = False) -> dict[str, str]:
    helper = find_script("ua_airraid_helper.py")
    data_dir = find_data_dir()
    cmd = [
        sys.executable, str(helper), "poll",
        *helper_common_args(cfg, data_dir),
        "--notify", "1" if cfg.get("notify", True) else "0",
        "--sound", "1" if cfg.get("sound", True) else "0",
    ]
    if force_summary:
        cmd.append("--force-summary")

    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        return {
            "LEVEL": "offline",
            "COLOR": COLORS["offline"],
            "DURATION": "",
            "REGION": str(cfg.get("region_id", "31")),
            "TOOLTIP": "UA Air Raid Alert — помилка опитування",
        }
    return parse_kv(proc.stdout)


def format_cached_tooltip(cfg: dict[str, Any]) -> str:
    st_path = cache_dir() / "state.json"
    try:
        if st_path.is_file():
            st = json.loads(st_path.read_text(encoding="utf-8"))
            checked = float(st.get("lastCheckedAt") or 0)
            if isinstance(st, dict) and checked > 0 and (time.time() - checked) <= 60:
                level = str(st.get("level") or "offline")
                region = str(st.get("regionName") or cfg.get("region_id", "31"))
                label = STATE_LABELS.get(level, level)
                lines = [region, label]
                summary = st.get("summary")
                if isinstance(summary, dict):
                    rc = summary.get("redCount")
                    yc = summary.get("yellowCount")
                    if isinstance(rc, int) and isinstance(yc, int) and (rc >= 0 or yc >= 0):
                        lines.append(f"Україна: червоних — {max(0, rc)}, жовтих — {max(0, yc)}")
                return "\n".join(lines)
    except Exception:
        pass
    kv = run_poll(cfg, force_summary=False)
    return kv.get("TOOLTIP") or "UA Air Raid Alert"


def format_output(kv: dict[str, str], cfg: dict[str, Any], fmt: str) -> str:
    level = kv.get("LEVEL") or "offline"
    if level not in COLORS:
        level = "offline"
    color = kv.get("COLOR") or COLORS[level]
    if not color.startswith("#"):
        color = COLORS[level]
    duration = kv.get("DURATION") or ""
    show_dur = bool(cfg.get("show_duration", False))
    active_dur = duration if (show_dur and level in ("yellow", "red") and duration) else ""
    tooltip_raw = kv.get("TOOLTIP") or f"UA Air Raid Alert ({STATE_LABELS[level]})"

    if fmt == "json":
        text = f"● {active_dur}" if active_dur else "●"
        return json.dumps(
            {
                "text": text,
                "alt": level,
                "color": color,
                "tooltip": tooltip_raw,
                "class": ["ua-airraid", level],
            },
            ensure_ascii=False,
        )
    if fmt == "ashell-json":
        return json.dumps(
            {
                "text": active_dur,
                "alt": level,
                "tooltip": tooltip_raw,
            },
            ensure_ascii=False,
        )
    if fmt == "polybar":
        inner = f"● {active_dur}" if active_dur else "●"
        return f"%{{F{color}}}{inner}%{{F-}}"
    if fmt == "pango":
        inner = html.escape(f"● {active_dur}" if active_dur else "●", quote=False)
        return f"<span foreground='{color}'>{inner}</span>"
    if fmt == "tooltip":
        return tooltip_raw
    raise ValueError(f"Unsupported format: {fmt}")


def signal_watchers() -> None:
    wdir = watchers_dir()
    if wdir.is_dir():
        for pid_file in list(wdir.glob("*.pid")):
            try:
                pid = int(pid_file.read_text(encoding="utf-8").strip())
                os.kill(pid, signal.SIGUSR1)
            except ProcessLookupError:
                try:
                    pid_file.unlink()
                except OSError:
                    pass
            except Exception:
                pass
    try:
        subprocess.run(
            ["pkill", "-RTMIN+8", "waybar"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except FileNotFoundError:
        pass


def cmd_status(args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    if args.format == "tooltip":
        print(format_cached_tooltip(cfg))
        return 0
    kv = run_poll(cfg, force_summary=args.force_summary)
    sync_region_override_to_config(cfg)
    print(format_output(kv, cfg, args.format))
    return 0


def cmd_watch(args: argparse.Namespace) -> int:
    wake_event = threading.Event()
    stop_event = threading.Event()

    def _on_wake(_sig: int, _frame: Any) -> None:
        wake_event.set()

    def _on_stop(_sig: int, _frame: Any) -> None:
        stop_event.set()
        wake_event.set()

    signal.signal(signal.SIGUSR1, _on_wake)
    signal.signal(signal.SIGTERM, _on_stop)
    signal.signal(signal.SIGINT, _on_stop)

    wdir = watchers_dir()
    wdir.mkdir(parents=True, exist_ok=True)
    pid_file = wdir / f"{os.getpid()}.pid"
    pid_file.write_text(str(os.getpid()), encoding="utf-8")

    try:
        while not stop_event.is_set():
            cfg = sync_region_override_to_config(load_config())
            kv = run_poll(cfg, force_summary=False)
            sync_region_override_to_config(cfg)
            line = format_output(kv, cfg, args.format)
            print(line, flush=True)

            interval = max(10, min(60, int(cfg.get("poll_interval", 15) or 15)))
            wake_event.wait(timeout=interval)
            wake_event.clear()
    finally:
        try:
            pid_file.unlink()
        except OSError:
            pass
    return 0


def cmd_refresh(_args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    run_poll(cfg, force_summary=True)
    sync_region_override_to_config(cfg)
    signal_watchers()
    return 0


def cmd_popup(_args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    popup = find_script("ua_airraid_popup.py")
    data_dir = find_data_dir()
    cmd = [
        sys.executable, str(popup),
        *helper_common_args(cfg, data_dir),
        "--notify", "1" if cfg.get("notify", True) else "0",
        "--sound", "1" if cfg.get("sound", True) else "0",
    ]
    subprocess.run(cmd, check=False)
    sync_region_override_to_config(cfg)
    signal_watchers()
    return 0


def cmd_test(args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    helper = find_script("ua_airraid_helper.py")
    data_dir = find_data_dir()
    cmd = [
        sys.executable, str(helper), "test",
        "--kind", args.kind,
        *helper_common_args(cfg, data_dir),
    ]
    return subprocess.run(cmd, check=False).returncode


def cmd_set_region(args: argparse.Namespace) -> int:
    cfg = load_config()
    cfg["region_id"] = str(args.region_id).strip()
    save_config(cfg)
    helper = find_script("ua_airraid_helper.py")
    subprocess.run(
        [sys.executable, str(helper), "set-region", "--region-id", cfg["region_id"]],
        check=False,
    )
    signal_watchers()
    return 0


def cmd_toggle(args: argparse.Namespace) -> int:
    cfg = load_config()
    key = args.key
    cfg[key] = not bool(cfg.get(key, DEFAULT_CONFIG.get(key, False)))
    save_config(cfg)
    signal_watchers()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Shared UA Air Raid Alert bar runner")
    sub = parser.add_subparsers(dest="cmd")

    p_status = sub.add_parser("status", help="Poll once and print formatted output")
    p_status.add_argument(
        "--format",
        choices=["json", "ashell-json", "polybar", "pango", "tooltip"],
        default="json",
    )
    p_status.add_argument("--force-summary", action="store_true")
    p_status.set_defaults(func=cmd_status)

    p_watch = sub.add_parser("watch", help="Stream updates line-by-line (SIGUSR1 wakes immediately)")
    p_watch.add_argument(
        "--format",
        choices=["json", "ashell-json", "polybar", "pango"],
        default="json",
    )
    p_watch.set_defaults(func=cmd_watch)

    p_refresh = sub.add_parser("refresh", help="Force summary refresh and wake watchers")
    p_refresh.set_defaults(func=cmd_refresh)

    p_popup = sub.add_parser("popup", help="Open GTK4/zenity popup and wake watchers on close")
    p_popup.set_defaults(func=cmd_popup)

    p_test = sub.add_parser("test", help="Send test notification and sound")
    p_test.add_argument("--kind", choices=["red", "yellow", "clear"], required=True)
    p_test.set_defaults(func=cmd_test)

    p_set = sub.add_parser("set-region", help="Persist region_id and wake watchers")
    p_set.add_argument("--region-id", required=True)
    p_set.set_defaults(func=cmd_set_region)

    p_toggle = sub.add_parser("toggle", help="Toggle boolean config key and wake watchers")
    p_toggle.add_argument("--key", choices=["show_duration", "notify", "sound"], required=True)
    p_toggle.set_defaults(func=cmd_toggle)

    if len(sys.argv) == 1:
        args = parser.parse_args(["status"])
    else:
        args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
