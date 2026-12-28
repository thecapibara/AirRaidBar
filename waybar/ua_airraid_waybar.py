#!/usr/bin/env python3
"""Waybar custom module wrapper for UA Air Raid Alert (AirRaidBar).

Reuses ua_airraid_helper.py and ua_airraid_popup.py (stdlib Python 3 only).
"""

from __future__ import annotations

import argparse
import html
import json
import os
import pathlib
import subprocess
import sys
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


def config_path() -> pathlib.Path:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return pathlib.Path(base) / "ua-airraid" / "config.json"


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


def cache_dir() -> pathlib.Path:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return pathlib.Path(base) / "ua-airraid"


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


def save_config(cfg: dict[str, Any]) -> None:
    p = config_path()
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(p)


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


def signal_waybar(sig: int = 8) -> None:
    try:
        subprocess.run(
            ["pkill", f"-RTMIN+{sig}", "waybar"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except FileNotFoundError:
        pass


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
            "DURATION": "",
            "REGION": str(cfg.get("region_id", "31")),
            "TOOLTIP": "UA Air Raid Alert — помилка опитування",
        }
    return parse_kv(proc.stdout)


def format_waybar_json(kv: dict[str, str], cfg: dict[str, Any]) -> dict[str, Any]:
    level = kv.get("LEVEL") or "offline"
    if level not in ("clear", "yellow", "red", "offline"):
        level = "offline"
    duration = kv.get("DURATION") or ""
    show_dur = bool(cfg.get("show_duration", False))
    text = f"● {duration}" if (show_dur and level in ("yellow", "red") and duration) else "●"
    tooltip_raw = kv.get("TOOLTIP") or f"UA Air Raid Alert ({level})"
    tooltip = html.escape(tooltip_raw, quote=False)
    return {
        "text": text,
        "alt": level,
        "tooltip": tooltip,
        "class": ["ua-airraid", level],
    }


def cmd_status(args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    kv = run_poll(cfg, force_summary=args.force_summary)
    sync_region_override_to_config(cfg)
    payload = format_waybar_json(kv, cfg)
    print(json.dumps(payload, ensure_ascii=False))
    return 0


def cmd_refresh(_args: argparse.Namespace) -> int:
    cfg = sync_region_override_to_config(load_config())
    run_poll(cfg, force_summary=True)
    sync_region_override_to_config(cfg)
    signal_waybar()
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
    signal_waybar()
    return 0


def cmd_test(args: argparse.Namespace) -> int:
    cfg = load_config()
    helper = find_script("ua_airraid_helper.py")
    data_dir = find_data_dir()
    cmd = [
        sys.executable, str(helper), "test",
        "--kind", args.kind,
        *helper_common_args(cfg, data_dir),
    ]
    proc = subprocess.run(cmd, check=False)
    return proc.returncode


def cmd_set_region(args: argparse.Namespace) -> int:
    cfg = load_config()
    cfg["region_id"] = str(args.region_id).strip()
    save_config(cfg)
    helper = find_script("ua_airraid_helper.py")
    subprocess.run(
        [sys.executable, str(helper), "set-region", "--region-id", cfg["region_id"]],
        check=False,
    )
    signal_waybar()
    return 0


def cmd_toggle(args: argparse.Namespace) -> int:
    cfg = load_config()
    key = args.key
    cfg[key] = not bool(cfg.get(key, DEFAULT_CONFIG.get(key, False)))
    save_config(cfg)
    signal_waybar()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="UA Air Raid Alert module for Waybar")
    sub = parser.add_subparsers(dest="cmd")

    p_status = sub.add_parser("status", help="Poll API and print Waybar JSON")
    p_status.add_argument("--force-summary", action="store_true")
    p_status.set_defaults(func=cmd_status)

    p_refresh = sub.add_parser("refresh", help="Force refresh and signal Waybar")
    p_refresh.set_defaults(func=cmd_refresh)

    p_popup = sub.add_parser("popup", help="Open GTK4/zenity status & search popup")
    p_popup.set_defaults(func=cmd_popup)

    p_test = sub.add_parser("test", help="Send test notification and sound")
    p_test.add_argument("--kind", choices=["red", "yellow", "clear"], required=True)
    p_test.set_defaults(func=cmd_test)

    p_set = sub.add_parser("set-region", help="Persist region_id and reset ETag")
    p_set.add_argument("--region-id", required=True)
    p_set.set_defaults(func=cmd_set_region)

    p_toggle = sub.add_parser("toggle", help="Toggle boolean config key")
    p_toggle.add_argument("--key", choices=["show_duration", "notify", "sound"], required=True)
    p_toggle.set_defaults(func=cmd_toggle)

    if len(sys.argv) == 1:
        args = parser.parse_args(["status"])
    else:
        args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
