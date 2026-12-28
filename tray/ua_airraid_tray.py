#!/usr/bin/env python3
"""Universal System Tray / AppIndicator applet for UA Air Raid Alert (AirRaidBar).

Works on Cinnamon, XFCE, MATE, LXQt, Budgie, GNOME (with AppIndicator), and others.
Backend fallback order: AyatanaAppIndicator3 -> AppIndicator3 -> Gtk.StatusIcon.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import subprocess
import sys
import threading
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

LEVEL_LABELS = {
    "clear": "Немає тривоги",
    "yellow": "Жовтий рівень тривоги",
    "red": "Червоний рівень тривоги",
    "offline": "Немає зв'язку",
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


def read_summary_stats() -> tuple[int, int]:
    st_path = cache_dir() / "state.json"
    try:
        if st_path.is_file():
            data = json.loads(st_path.read_text(encoding="utf-8"))
            summary = data.get("summary") if isinstance(data, dict) else None
            if isinstance(summary, dict):
                rc = int(summary.get("redCount", -1))
                yc = int(summary.get("yellowCount", -1))
                return rc, yc
    except Exception:
        pass
    return -1, -1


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


def icons_dir() -> pathlib.Path:
    return SCRIPT_DIR / "icons"


def parse_kv(stdout: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for line in stdout.splitlines():
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        out[k.strip()] = v.replace("\\n", "\n").replace("\\r", "\r")
    return out


def helper_common_args(cfg: dict[str, Any], data_dir: pathlib.Path) -> list[str]:
    return [
        "--region-id", str(cfg.get("region_id", "31")),
        "--data-dir", str(data_dir),
        "--critical-red", "1" if cfg.get("critical_red", True) else "0",
        "--sound-red", str(cfg.get("sound_red", "")),
        "--sound-yellow", str(cfg.get("sound_yellow", "")),
        "--sound-clear", str(cfg.get("sound_clear", "")),
    ]


def check_environment() -> int:
    missing_icons = [
        lvl for lvl in ("clear", "yellow", "red", "offline")
        if not (icons_dir() / f"ua-airraid-{lvl}.svg").is_file()
    ]
    if missing_icons:
        print(f"Missing tray icons: {', '.join(missing_icons)}", file=sys.stderr)
        return 1

    helper = find_script("ua_airraid_helper.py")
    if not helper.is_file():
        print(f"Missing helper script: {helper}", file=sys.stderr)
        return 1

    backend = "none"
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk  # noqa: F401
        backend = "Gtk.StatusIcon"
        try:
            gi.require_version("AyatanaAppIndicator3", "0.1")
            from gi.repository import AyatanaAppIndicator3  # noqa: F401
            backend = "AyatanaAppIndicator3"
        except Exception:
            try:
                gi.require_version("AppIndicator3", "0.1")
                from gi.repository import AppIndicator3  # noqa: F401
                backend = "AppIndicator3"
            except Exception:
                pass
    except Exception as exc:
        print(f"GTK3/PyGObject unavailable: {exc}", file=sys.stderr)
        print("OK (config & assets valid, GUI backend missing)")
        return 0

    print(f"OK (backend={backend}, helper={helper}, icons={icons_dir()})")
    return 0


def run_tray() -> int:
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import GLib, Gtk

    AppIndicator = None
    backend = "statusicon"
    try:
        gi.require_version("AyatanaAppIndicator3", "0.1")
        from gi.repository import AyatanaAppIndicator3 as AppIndicator
        backend = "ayatana"
    except Exception:
        try:
            gi.require_version("AppIndicator3", "0.1")
            from gi.repository import AppIndicator3 as AppIndicator
            backend = "appindicator"
        except Exception:
            AppIndicator = None

    class AirRaidTray:
        def __init__(self) -> None:
            self.cfg = load_config()
            self.helper = find_script("ua_airraid_helper.py")
            self.popup = find_script("ua_airraid_popup.py")
            self.data_dir = find_data_dir()
            self.polling = False
            self.poll_source = 0

            self.menu = Gtk.Menu()
            self.status_item = Gtk.MenuItem(label="UA Air Raid Alert — завантаження…")
            self.status_item.set_sensitive(False)
            self.menu.append(self.status_item)

            self.stats_item = Gtk.MenuItem(label="")
            self.stats_item.set_sensitive(False)
            self.stats_item.set_no_show_all(True)
            self.menu.append(self.stats_item)

            self.menu.append(Gtk.SeparatorMenuItem())

            details_item = Gtk.MenuItem(label="Деталі та пошук громади")
            details_item.connect("activate", self.on_open_popup)
            self.menu.append(details_item)

            refresh_item = Gtk.MenuItem(label="Оновити зараз")
            refresh_item.connect("activate", lambda *_: self.poll_async(force_summary=True))
            self.menu.append(refresh_item)

            test_menu = Gtk.Menu()
            for kind, label in (
                ("red", "Червона тривога"),
                ("yellow", "Жовта тривога"),
                ("clear", "Відбій тривоги"),
            ):
                ti = Gtk.MenuItem(label=label)
                ti.connect("activate", lambda _w, k=kind: self.test_async(k))
                test_menu.append(ti)
            test_root = Gtk.MenuItem(label="Тест сповіщення")
            test_root.set_submenu(test_menu)
            self.menu.append(test_root)

            self.menu.append(Gtk.SeparatorMenuItem())

            self.dur_check = Gtk.CheckMenuItem(label="Показувати тривалість")
            self.dur_check.set_active(bool(self.cfg.get("show_duration", False)))
            self.dur_check.connect("toggled", lambda w: self.on_toggle("show_duration", w.get_active()))
            self.menu.append(self.dur_check)

            self.notify_check = Gtk.CheckMenuItem(label="Сповіщення")
            self.notify_check.set_active(bool(self.cfg.get("notify", True)))
            self.notify_check.connect("toggled", lambda w: self.on_toggle("notify", w.get_active()))
            self.menu.append(self.notify_check)

            self.sound_check = Gtk.CheckMenuItem(label="Звук")
            self.sound_check.set_active(bool(self.cfg.get("sound", True)))
            self.sound_check.connect("toggled", lambda w: self.on_toggle("sound", w.get_active()))
            self.menu.append(self.sound_check)

            self.menu.append(Gtk.SeparatorMenuItem())

            quit_item = Gtk.MenuItem(label="Вихід")
            quit_item.connect("activate", lambda *_: Gtk.main_quit())
            self.menu.append(quit_item)
            self.menu.show_all()

            self.indicator = None
            self.status_icon = None
            if AppIndicator is not None:
                self.indicator = AppIndicator.Indicator.new(
                    "ua-airraid",
                    "ua-airraid-offline",
                    AppIndicator.IndicatorCategory.SYSTEM_SERVICES,
                )
                self.indicator.set_icon_theme_path(str(icons_dir()))
                self.indicator.set_status(AppIndicator.IndicatorStatus.ACTIVE)
                self.indicator.set_menu(self.menu)
            else:
                self.status_icon = Gtk.StatusIcon()
                self.status_icon.set_from_file(str(icons_dir() / "ua-airraid-offline.svg"))
                self.status_icon.set_tooltip_text("UA Air Raid Alert")
                self.status_icon.connect("activate", self.on_open_popup)
                self.status_icon.connect("popup-menu", self.on_status_popup)

            self.last_kv: dict[str, str] = {"LEVEL": "offline"}
            self.schedule_poll()
            self.poll_async(force_summary=True)

        def on_status_popup(self, icon: Any, button: int, activate_time: int) -> None:
            self.menu.popup(None, None, Gtk.StatusIcon.position_menu, icon, button, activate_time)

        def on_toggle(self, key: str, value: bool) -> None:
            self.cfg = load_config()
            self.cfg[key] = bool(value)
            save_config(self.cfg)
            self.apply_ui(self.last_kv)

        def on_open_popup(self, *_args: Any) -> None:
            self.cfg = sync_region_override_to_config(load_config())
            cmd = [
                sys.executable, str(self.popup),
                *helper_common_args(self.cfg, self.data_dir),
                "--notify", "1" if self.cfg.get("notify", True) else "0",
                "--sound", "1" if self.cfg.get("sound", True) else "0",
            ]
            def _run() -> None:
                subprocess.run(cmd, check=False)
                sync_region_override_to_config(load_config())
                GLib.idle_add(self.poll_async, True)
            threading.Thread(target=_run, daemon=True).start()

        def test_async(self, kind: str) -> None:
            cmd = [
                sys.executable, str(self.helper), "test",
                "--kind", kind,
                *helper_common_args(self.cfg, self.data_dir),
            ]
            threading.Thread(target=lambda: subprocess.run(cmd, check=False), daemon=True).start()

        def schedule_poll(self) -> None:
            if self.poll_source:
                GLib.source_remove(self.poll_source)
            interval = max(10, min(60, int(self.cfg.get("poll_interval", 15) or 15)))
            self.poll_source = GLib.timeout_add_seconds(interval, self._on_timer)

        def _on_timer(self) -> bool:
            self.poll_async(force_summary=False)
            return True

        def poll_async(self, force_summary: bool = False) -> bool:
            if self.polling:
                return False
            self.polling = True
            self.cfg = sync_region_override_to_config(load_config())
            cmd = [
                sys.executable, str(self.helper), "poll",
                *helper_common_args(self.cfg, self.data_dir),
                "--notify", "1" if self.cfg.get("notify", True) else "0",
                "--sound", "1" if self.cfg.get("sound", True) else "0",
            ]
            if force_summary:
                cmd.append("--force-summary")

            def _worker() -> None:
                kv: dict[str, str] = {"LEVEL": "offline"}
                try:
                    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
                    if proc.returncode == 0:
                        kv = parse_kv(proc.stdout)
                except Exception:
                    pass
                GLib.idle_add(self._finish_poll, kv)

            threading.Thread(target=_worker, daemon=True).start()
            return False

        def _finish_poll(self, kv: dict[str, str]) -> bool:
            self.polling = False
            self.cfg = sync_region_override_to_config(load_config())
            self.last_kv = kv
            self.apply_ui(kv)
            return False

        def apply_ui(self, kv: dict[str, str]) -> None:
            level = kv.get("LEVEL") or "offline"
            if level not in ("clear", "yellow", "red", "offline"):
                level = "offline"
            region = kv.get("REGION") or str(self.cfg.get("region_id", "31"))
            duration = kv.get("DURATION") or ""
            label_text = LEVEL_LABELS.get(level, level)
            show_dur = bool(self.cfg.get("show_duration", False))

            self.status_item.set_label(f"{region}: {label_text}" + (f" ({duration})" if duration else ""))
            red_cnt, yellow_cnt = read_summary_stats()
            if red_cnt >= 0 or yellow_cnt >= 0:
                self.stats_item.set_label(
                    f"Україна: червоних — {max(0, red_cnt)}, жовтих — {max(0, yellow_cnt)}"
                )
                self.stats_item.show()
            else:
                self.stats_item.hide()
            tooltip = kv.get("TOOLTIP") or f"UA Air Raid Alert — {region}: {label_text}"

            if self.indicator is not None:
                self.indicator.set_icon_full(f"ua-airraid-{level}", label_text)
                if show_dur and level in ("yellow", "red") and duration:
                    self.indicator.set_label(duration, "")
                else:
                    self.indicator.set_label("", "")
                self.indicator.set_title(f"UA Air Raid Alert ({label_text})")
            elif self.status_icon is not None:
                self.status_icon.set_from_file(str(icons_dir() / f"ua-airraid-{level}.svg"))
                self.status_icon.set_tooltip_text(tooltip)

    _tray = AirRaidTray()
    print(f"UA Air Raid Alert tray started (backend={backend})", flush=True)
    Gtk.main()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="UA Air Raid Alert System Tray / AppIndicator")
    parser.add_argument("--check", action="store_true", help="Validate environment and assets without launching UI")
    args = parser.parse_args()
    if args.check:
        return check_environment()
    return run_tray()


if __name__ == "__main__":
    raise SystemExit(main())
