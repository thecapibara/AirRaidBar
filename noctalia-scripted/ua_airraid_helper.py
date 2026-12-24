#!/usr/bin/env python3
"""Backend helper for Noctalia scripted bar widget (UA Air Raid Alert).

Uses Python stdlib only so it works on Ubuntu/Mint, Fedora/RHEL, Arch, openSUSE.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

API_BASE = "https://siren.pp.ua/api/v3"

COLORS = {
    "clear": "#22c55e",
    "yellow": "#eab308",
    "red": "#ef4444",
    "offline": "#9ca3af",
}

LEVEL_RANK = {"clear": 0, "yellow": 1, "red": 2}

STATE_LABELS = {
    "clear": "Немає тривоги",
    "yellow": "Жовтий рівень тривоги",
    "red": "Червоний рівень тривоги",
    "offline": "Немає зв'язку",
}

STATE_DESCS = {
    "clear": "Активних загроз для обраної локації не зафіксовано.",
    "yellow": "Підвищена увага — загроза ударних БПЛА.",
    "red": "Ракетна небезпека або масована атака! Негайно в укриття.",
    "offline": "Не вдалося отримати дані від siren.pp.ua.",
}

THREAT_LABELS = {
    "AIR": "Повітряна тривога",
    "ARTILLERY": "Загроза артобстрілу",
    "URBAN_FIGHTS": "Вуличні бої",
    "CHEMICAL": "Хімічна загроза",
    "NUCLEAR": "Радіаційна загроза",
}

SOUND_FILES = {
    "red": "alert_red.wav",
    "yellow": "alert_yellow.wav",
    "clear": "all_clear.wav",
}


def cache_dir() -> pathlib.Path:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    d = pathlib.Path(base) / "ua-airraid"
    d.mkdir(parents=True, exist_ok=True)
    return d


def read_json(path: pathlib.Path) -> Any:
    try:
        if path.is_file():
            return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return None
    return None


def write_json(path: pathlib.Path, value: Any) -> None:
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)


def parse_iso_ts(raw: Any) -> float | None:
    if not isinstance(raw, str) or not raw:
        return None
    try:
        s = raw.strip()
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        # Trim sub-second precision beyond microseconds (Python 3.10/3.12 compatibility)
        if "." in s:
            head, rest = s.split(".", 1)
            tz_idx = -1
            for sep in ("+", "-"):
                idx = rest.find(sep)
                if idx != -1:
                    tz_idx = idx
                    break
            if tz_idx != -1:
                frac, tz = rest[:tz_idx], rest[tz_idx:]
            else:
                frac, tz = rest, ""
            frac = frac[:6].ljust(6, "0")
            s = f"{head}.{frac}{tz}"
        parsed = dt.datetime.fromisoformat(s)
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=dt.timezone.utc)
        return parsed.timestamp()
    except Exception:
        return None


def format_duration_uk(seconds: float | None) -> str:
    if seconds is None or seconds < 0:
        return ""
    total = int(seconds)
    if total < 60:
        return "<1 хв"
    mins = total // 60
    if mins < 60:
        return f"{mins} хв"
    hours = mins // 60
    rem_mins = mins % 60
    if hours < 24:
        return f"{hours} г" if rem_mins == 0 else f"{hours} г {rem_mins} хв"
    days = hours // 24
    rem_hours = hours % 24
    return f"{days} д" if rem_hours == 0 else f"{days} д {rem_hours} г"


def format_ts_uk(epoch: float | None, now_epoch: float | None = None) -> str:
    if not epoch:
        return "—"
    local_dt = dt.datetime.fromtimestamp(epoch).astimezone()
    ref_dt = dt.datetime.fromtimestamp(now_epoch or time.time()).astimezone()
    if local_dt.date() == ref_dt.date():
        return local_dt.strftime("%H:%M")
    return local_dt.strftime("%d.%m %H:%M")


def load_regions_index(data_dir: pathlib.Path) -> dict[str, dict[str, str]]:
    snap = read_json(cache_dir() / "regions_cache.json") or read_json(data_dir / "regions_snapshot.json")
    index: dict[str, dict[str, str]] = {}
    if not isinstance(snap, dict):
        return index
    for st in snap.get("states") or []:
        if not isinstance(st, dict) or st.get("regionId") is None:
            continue
        st_id = str(st["regionId"])
        st_name = str(st.get("regionName") or "")
        index[st_id] = {"id": st_id, "name": st_name, "type": "State", "oblast": "", "district": ""}
        for dist in st.get("regionChildIds") or []:
            if not isinstance(dist, dict) or dist.get("regionId") is None:
                continue
            d_id = str(dist["regionId"])
            d_name = str(dist.get("regionName") or "")
            index[d_id] = {"id": d_id, "name": d_name, "type": "District", "oblast": st_name, "district": ""}
            for comm in dist.get("regionChildIds") or []:
                if not isinstance(comm, dict) or comm.get("regionId") is None:
                    continue
                c_id = str(comm["regionId"])
                c_name = str(comm.get("regionName") or "")
                index[c_id] = {
                    "id": c_id,
                    "name": c_name,
                    "type": "Community",
                    "oblast": st_name,
                    "district": d_name,
                }
    return index


def parse_region_status(data: Any, fallback_name: str) -> dict[str, Any] | None:
    if not isinstance(data, list) or not data or not isinstance(data[0], dict):
        return None
    entry = data[0]
    active_alerts = entry.get("activeAlerts") or []
    level = "clear"
    types: list[str] = []
    seen_types: set[str] = set()
    started_at: float | None = None

    for alert in active_alerts:
        if not isinstance(alert, dict):
            continue
        a_type = alert.get("type")
        if isinstance(a_type, str) and a_type and a_type not in seen_types:
            seen_types.add(a_type)
            types.append(a_type)

        alert_level = "red"  # missing level treated as red for safety
        levels = alert.get("activeAlertLevels") or []
        if isinstance(levels, list) and levels:
            best_rank = -1
            for lv in levels:
                if not isinstance(lv, dict):
                    continue
                raw = str(lv.get("alertLevel") or "").lower()
                cand = "yellow" if raw == "yellow" else "red"
                if LEVEL_RANK[cand] > best_rank:
                    best_rank = LEVEL_RANK[cand]
                    alert_level = cand
                created = parse_iso_ts(lv.get("createdAt"))
                if created is not None and (started_at is None or created < started_at):
                    started_at = created

        if started_at is None:
            upd = parse_iso_ts(alert.get("lastUpdate"))
            if upd is not None:
                started_at = upd

        if LEVEL_RANK[alert_level] > LEVEL_RANK[level]:
            level = alert_level

    types.sort()
    last_update = parse_iso_ts(entry.get("lastUpdate"))
    if level != "clear" and started_at is None:
        started_at = last_update

    return {
        "regionId": str(entry.get("regionId") or ""),
        "regionName": str(entry.get("regionName") or fallback_name),
        "regionType": str(entry.get("regionType") or ""),
        "level": level,
        "types": types,
        "startedAt": started_at,
        "lastUpdate": last_update,
    }


def parse_summary(data: Any) -> dict[str, int] | None:
    if not isinstance(data, list):
        return None
    red_count = 0
    yellow_count = 0
    for entry in data:
        if not isinstance(entry, dict):
            continue
        alerts = entry.get("activeAlerts") or []
        if not alerts:
            continue
        highest = "clear"
        for alert in alerts:
            if not isinstance(alert, dict):
                continue
            levels = alert.get("activeAlertLevels") or []
            alert_level = "red"
            if isinstance(levels, list) and levels:
                best_rank = -1
                for lv in levels:
                    raw = str(lv.get("alertLevel") or "").lower() if isinstance(lv, dict) else ""
                    cand = "yellow" if raw == "yellow" else "red"
                    if LEVEL_RANK[cand] > best_rank:
                        best_rank = LEVEL_RANK[cand]
                        alert_level = cand
            if LEVEL_RANK[alert_level] > LEVEL_RANK[highest]:
                highest = alert_level
        if highest == "red":
            red_count += 1
        elif highest == "yellow":
            yellow_count += 1
    return {"redCount": red_count, "yellowCount": yellow_count, "totalAreas": red_count + yellow_count}


def resolve_sound_path(kind: str, data_dir: pathlib.Path, custom_path: str) -> str:
    custom = (custom_path or "").strip()
    if custom:
        expanded = os.path.expanduser(custom)
        if os.path.isfile(expanded) and os.access(expanded, os.R_OK):
            return expanded
    fallback = data_dir / "sounds" / SOUND_FILES.get(kind, "all_clear.wav")
    if fallback.is_file():
        return str(fallback)
    return ""


def play_sound_detached(file_path: str) -> None:
    if not file_path:
        return
    players = [
        ("pw-play", [file_path]),
        ("paplay", [file_path]),
        ("canberra-gtk-play", ["-f", file_path]),
        ("aplay", ["-q", file_path]),
        ("ffplay", ["-nodisp", "-autoexit", "-loglevel", "quiet", file_path]),
    ]
    for bin_name, argv in players:
        exe = shutil.which(bin_name)
        if exe:
            try:
                subprocess.Popen(
                    [exe, *argv],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    stdin=subprocess.DEVNULL,
                    start_new_session=True,
                )
            except Exception:
                pass
            return


def send_notify(title: str, body: str, urgency: str = "normal") -> bool:
    exe = shutil.which("notify-send")
    if not exe:
        return False
    try:
        subprocess.Popen(
            [exe, "-u", urgency, "-a", "UA Air Raid Alert", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
        return True
    except Exception:
        return False


def build_transition_notification(prev: str, nxt: str, region: str, duration_sec: float | None) -> tuple[str, str, str]:
    if nxt == "red":
        title = "Підвищення: ЧЕРВОНА ТРИВОГА" if prev == "yellow" else "ЧЕРВОНИЙ РІВЕНЬ ТРИВОГИ"
        body = f"{region} — ракетна небезпека або масована атака. Негайно прямуйте в укриття."
        return title, body, "critical"
    if nxt == "yellow":
        title = "Рівень знижено до жовтого" if prev == "red" else "Жовтий рівень тривоги"
        body = f"{region} — загроза ударних БПЛА. Будьте пильними."
        return title, body, "normal"
    dur = format_duration_uk(duration_sec)
    if dur:
        body = f"{region} — тривогу скасовано (тривала {dur})."
    else:
        body = f"{region} — тривогу скасовано."
    return "Відбій тривоги", body, "normal"


def build_test_notification(kind: str, region: str) -> tuple[str, str, str]:
    if kind == "red":
        return (
            "Тестове сповіщення про тривогу (Червоний рівень)",
            f"Це тестове сповіщення про повітряну тривогу для {region}. Реальної загрози немає — перевірка сповіщення та звуку.",
            "critical",
        )
    if kind == "yellow":
        return (
            "Тестове сповіщення про тривогу (Жовтий рівень)",
            f"Це тестове сповіщення про жовтий рівень тривоги для {region}. Реальної загрози немає — перевірка сповіщення та звуку.",
            "normal",
        )
    return (
        "Тестове сповіщення про відбій тривоги",
        f"Це тестове сповіщення про відбій повітряної тривоги для {region}. Перевірка сповіщення та звуку.",
        "normal",
    )


def escape_kv(value: str) -> str:
    return value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "")


def http_get(url: str, etag: str = "", timeout: float = 8.0) -> tuple[int, str, str]:
    headers = {"Accept": "application/json", "User-Agent": "ua-airraid-noctalia/1.0"}
    if etag:
        headers["If-None-Match"] = etag
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read().decode("utf-8"), resp.headers.get("ETag") or ""
    except urllib.error.HTTPError as e:
        if e.code == 304:
            return 304, "", etag
        return e.code, "", ""
    except Exception:
        return 0, "", ""


def resolve_effective_region(config_region_id: str, state: dict[str, Any]) -> str:
    cfg_id = (config_region_id or "31").strip() or "31"
    cdir = cache_dir()
    override_path = cdir / "region_override.json"
    last_cfg = str(state.get("lastConfigRegionId") or "")
    # If the user explicitly changed the bar widget's own setting, clear popup override.
    if last_cfg and last_cfg != cfg_id:
        if override_path.exists():
            try:
                override_path.unlink()
            except Exception:
                pass
        return cfg_id
    ov = read_json(override_path)
    if isinstance(ov, dict) and str(ov.get("regionId") or "").strip():
        return str(ov["regionId"]).strip()
    return cfg_id


def build_tooltip(state: dict[str, Any], now: float) -> str:
    level = state.get("level") or "offline"
    name = state.get("regionName") or "—"
    oblast = state.get("regionOblast") or ""
    header = f"{name} ({oblast})" if oblast else name
    lines = [header, STATE_LABELS.get(level, level)]

    if level in ("red", "yellow") and state.get("startedAt"):
        lines.append(f"Початок: {format_ts_uk(state['startedAt'], now)}")
        lines.append(f"Триває: {format_duration_uk(max(0.0, now - float(state['startedAt'])))}")
    elif level == "clear" and state.get("lastAllClear"):
        lines.append(f"Останній відбій: {format_ts_uk(state['lastAllClear'], now)}")
    elif level == "offline" and state.get("error"):
        lines.append(f"Помилка: {state['error']}")

    types = state.get("types") or []
    if types:
        lines.append("Загрози: " + ", ".join(THREAT_LABELS.get(t, t) for t in types))

    if state.get("lastCheckedAt"):
        lines.append(f"Оновлено: {format_ts_uk(state['lastCheckedAt'], now)}")
    return "\n".join(lines)


def cmd_poll(args: argparse.Namespace) -> int:
    cdir = cache_dir()
    state_path = cdir / "state.json"
    etag_path = cdir / "etag.txt"
    data_dir = pathlib.Path(args.data_dir)
    now = time.time()

    state: dict[str, Any] = read_json(state_path) or {}
    cfg_region_id = (args.region_id or "31").strip() or "31"
    eff_region_id = resolve_effective_region(cfg_region_id, state)

    regions_index = load_regions_index(data_dir)
    reg_info = regions_index.get(eff_region_id, {})

    region_changed = str(state.get("regionId") or "") != eff_region_id
    prev_stable = None if region_changed else state.get("lastStableLevel")
    initialized = False if region_changed else bool(state.get("initialized"))
    prev_started_at = None if region_changed else state.get("startedAt")
    last_all_clear = None if region_changed else state.get("lastAllClear")

    old_etag = ""
    if (
        not region_changed
        and not args.force_summary
        and state.get("level") != "offline"
        and prev_stable is not None
        and etag_path.is_file()
    ):
        old_etag = etag_path.read_text(encoding="utf-8").strip()

    status_code, body, new_etag = http_get(
        f"{API_BASE}/alerts/{urllib.parse.quote(eff_region_id, safe='')}",
        etag=old_etag,
    )

    notify_title = ""
    notify_body = ""
    notify_urgency = "normal"

    if status_code == 304 and not region_changed:
        state["level"] = prev_stable or "clear"
        state["lastCheckedAt"] = now
        state["error"] = ""
        state["lastConfigRegionId"] = cfg_region_id
    elif status_code == 200 and body:
        try:
            decoded = json.loads(body)
        except Exception:
            decoded = None
        parsed = parse_region_status(decoded, reg_info.get("name") or state.get("regionName") or f"ID {eff_region_id}")
        if parsed is None:
            state["level"] = "offline"
            state["error"] = "Некоректна відповідь API"
            state["regionId"] = eff_region_id
            state["regionName"] = reg_info.get("name") or state.get("regionName") or f"ID {eff_region_id}"
            state["regionOblast"] = reg_info.get("oblast") or ""
            state["lastConfigRegionId"] = cfg_region_id
        else:
            if new_etag:
                etag_path.write_text(new_etag, encoding="utf-8")
            next_level = parsed["level"]
            if next_level == "clear" and parsed["lastUpdate"]:
                last_all_clear = parsed["lastUpdate"]

            if not initialized:
                initialized = True
                prev_stable = next_level
            elif prev_stable and prev_stable != next_level:
                dur_sec = None
                if next_level == "clear":
                    if isinstance(prev_started_at, (int, float)):
                        dur_sec = max(0.0, now - float(prev_started_at))
                    last_all_clear = parsed["lastUpdate"] or now
                n_title, n_body, n_urg = build_transition_notification(
                    prev_stable, next_level, parsed["regionName"], dur_sec
                )
                prev_stable = next_level
                if args.notify:
                    notify_title, notify_body, notify_urgency = n_title, n_body, n_urg
                    use_urg = "critical" if (n_urg == "critical" and args.critical_red) else "normal"
                    send_notify(n_title, n_body, use_urg)
                if args.sound:
                    custom_map = {
                        "red": args.sound_red,
                        "yellow": args.sound_yellow,
                        "clear": args.sound_clear,
                    }
                    play_sound_detached(resolve_sound_path(next_level, data_dir, custom_map.get(next_level, "")))
            else:
                prev_stable = next_level

            state.update(
                {
                    "regionId": eff_region_id,
                    "regionName": parsed["regionName"] or reg_info.get("name") or f"ID {eff_region_id}",
                    "regionOblast": reg_info.get("oblast") or "",
                    "regionType": parsed["regionType"] or reg_info.get("type") or "",
                    "level": next_level,
                    "types": parsed["types"],
                    "startedAt": parsed["startedAt"],
                    "lastUpdate": parsed["lastUpdate"],
                    "lastAllClear": last_all_clear,
                    "lastCheckedAt": now,
                    "lastStableLevel": prev_stable,
                    "initialized": initialized,
                    "lastConfigRegionId": cfg_region_id,
                    "error": "",
                }
            )
    else:
        state["regionId"] = eff_region_id
        state["regionName"] = reg_info.get("name") or state.get("regionName") or f"ID {eff_region_id}"
        state["regionOblast"] = reg_info.get("oblast") or ""
        state["level"] = "offline"
        state["error"] = f"HTTP {status_code}" if status_code > 0 else "Немає з'єднання з siren.pp.ua"
        state["lastConfigRegionId"] = cfg_region_id
        if etag_path.exists():
            try:
                etag_path.unlink()
            except Exception:
                pass
        if region_changed:
            state["types"] = []
            state["startedAt"] = None
            state["lastAllClear"] = None
            state["initialized"] = False
            state["lastStableLevel"] = None

    # Refresh nationwide summary at most once per 60s unless forced
    summary = state.get("summary") if isinstance(state.get("summary"), dict) else {}
    last_sum_ts = float(summary.get("updatedAt") or 0)
    if args.force_summary or (now - last_sum_ts) >= 60.0:
        s_code, s_body, _ = http_get(f"{API_BASE}/alerts", timeout=8.0)
        if s_code == 200 and s_body:
            try:
                parsed_sum = parse_summary(json.loads(s_body))
            except Exception:
                parsed_sum = None
            if parsed_sum is not None:
                parsed_sum["updatedAt"] = now
                state["summary"] = parsed_sum

    write_json(state_path, state)

    level = state.get("level") or "offline"
    color = COLORS.get(level, COLORS["offline"])
    duration = ""
    if level in ("red", "yellow") and state.get("startedAt"):
        duration = format_duration_uk(max(0.0, now - float(state["startedAt"])))

    tooltip = build_tooltip(state, now)
    print(f"LEVEL={level}")
    print(f"COLOR={color}")
    print(f"DURATION={escape_kv(duration)}")
    print(f"REGION={escape_kv(str(state.get('regionName') or ''))}")
    print(f"OBLAST={escape_kv(str(state.get('regionOblast') or ''))}")
    print(f"TOOLTIP={escape_kv(tooltip)}")
    if notify_title:
        print(f"NOTIFY_TITLE={escape_kv(notify_title)}")
        print(f"NOTIFY_BODY={escape_kv(notify_body)}")
        print(f"NOTIFY_URGENCY={notify_urgency}")
    return 0


def cmd_test(args: argparse.Namespace) -> int:
    data_dir = pathlib.Path(args.data_dir)
    cdir = cache_dir()
    state = read_json(cdir / "state.json") or {}
    eff_region_id = resolve_effective_region(args.region_id, state)
    regions_index = load_regions_index(data_dir)
    region_name = (
        state.get("regionName")
        if str(state.get("regionId") or "") == eff_region_id and state.get("regionName")
        else regions_index.get(eff_region_id, {}).get("name") or f"ID {eff_region_id}"
    )

    kind = args.kind
    title, body, urgency = build_test_notification(kind, str(region_name))
    use_urg = "critical" if (urgency == "critical" and args.critical_red) else "normal"
    custom_map = {
        "red": args.sound_red,
        "yellow": args.sound_yellow,
        "clear": args.sound_clear,
    }
    sound_path = resolve_sound_path(kind, data_dir, custom_map.get(kind, ""))
    play_sound_detached(sound_path)
    sent = send_notify(title, body, use_urg)

    print(f"TITLE={escape_kv(title)}")
    print(f"BODY={escape_kv(body)}")
    print(f"URGENCY={urgency}")
    print(f"SOUND={escape_kv(sound_path)}")
    print(f"NOTIFY_SEND={'1' if sent else '0'}")
    return 0


def cmd_set_region(args: argparse.Namespace) -> int:
    cdir = cache_dir()
    state = read_json(cdir / "state.json") or {}
    write_json(
        cdir / "region_override.json",
        {
            "regionId": str(args.region_id).strip(),
            "updatedAt": time.time(),
            "baseConfigRegionId": str(state.get("lastConfigRegionId") or ""),
        },
    )
    etag_path = cdir / "etag.txt"
    if etag_path.exists():
        etag_path.unlink()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="UA Air Raid Alert helper for Noctalia")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_poll = sub.add_parser("poll")
    p_poll.add_argument("--region-id", default="31")
    p_poll.add_argument("--data-dir", required=True)
    p_poll.add_argument("--notify", type=int, default=1)
    p_poll.add_argument("--critical-red", type=int, default=1)
    p_poll.add_argument("--sound", type=int, default=1)
    p_poll.add_argument("--sound-red", default="")
    p_poll.add_argument("--sound-yellow", default="")
    p_poll.add_argument("--sound-clear", default="")
    p_poll.add_argument("--force-summary", action="store_true")
    p_poll.set_defaults(func=cmd_poll)

    p_test = sub.add_parser("test")
    p_test.add_argument("--kind", choices=["red", "yellow", "clear"], required=True)
    p_test.add_argument("--region-id", default="31")
    p_test.add_argument("--data-dir", required=True)
    p_test.add_argument("--critical-red", type=int, default=1)
    p_test.add_argument("--sound-red", default="")
    p_test.add_argument("--sound-yellow", default="")
    p_test.add_argument("--sound-clear", default="")
    p_test.set_defaults(func=cmd_test)

    p_set = sub.add_parser("set-region")
    p_set.add_argument("--region-id", required=True)
    p_set.set_defaults(func=cmd_set_region)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
