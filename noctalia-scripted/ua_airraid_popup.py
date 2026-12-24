#!/usr/bin/env python3
"""Interactive GTK4 popup window for Noctalia scripted UA Air Raid Alert widget.

Falls back to zenity --info if PyGObject / GTK4 is unavailable.
"""

from __future__ import annotations

import argparse
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import threading
import time
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import ua_airraid_helper as helper  # noqa: E402


def toggle_existing_popup() -> bool:
    pid_file = helper.cache_dir() / "popup.pid"
    if pid_file.is_file():
        try:
            old_pid = int(pid_file.read_text(encoding="utf-8").strip())
            if old_pid != os.getpid():
                os.kill(old_pid, 0)
                os.kill(old_pid, signal.SIGTERM)
                try:
                    pid_file.unlink()
                except Exception:
                    pass
                return True
        except Exception:
            try:
                pid_file.unlink()
            except Exception:
                pass
    pid_file.write_text(str(os.getpid()), encoding="utf-8")
    return False


def clear_pid() -> None:
    pid_file = helper.cache_dir() / "popup.pid"
    try:
        if pid_file.is_file() and pid_file.read_text(encoding="utf-8").strip() == str(os.getpid()):
            pid_file.unlink()
    except Exception:
        pass


def flatten_regions(data_dir: pathlib.Path) -> list[dict[str, str]]:
    snap = helper.read_json(helper.cache_dir() / "regions_cache.json") or helper.read_json(
        data_dir / "regions_snapshot.json"
    )
    out: list[dict[str, str]] = []
    if not isinstance(snap, dict):
        return out
    for st in snap.get("states") or []:
        if not isinstance(st, dict) or st.get("regionId") is None:
            continue
        st_id = str(st["regionId"])
        st_name = str(st.get("regionName") or "")
        out.append(
            {
                "id": st_id,
                "name": st_name,
                "type": "Область / місто",
                "sub": "",
                "key": st_name.lower(),
            }
        )
        for dist in st.get("regionChildIds") or []:
            if not isinstance(dist, dict) or dist.get("regionId") is None:
                continue
            d_id = str(dist["regionId"])
            d_name = str(dist.get("regionName") or "")
            out.append(
                {
                    "id": d_id,
                    "name": d_name,
                    "type": "Район",
                    "sub": st_name,
                    "key": f"{d_name} {st_name}".lower(),
                }
            )
            for comm in dist.get("regionChildIds") or []:
                if not isinstance(comm, dict) or comm.get("regionId") is None:
                    continue
                c_id = str(comm["regionId"])
                c_name = str(comm.get("regionName") or "")
                out.append(
                    {
                        "id": c_id,
                        "name": c_name,
                        "type": "Громада",
                        "sub": f"{d_name} · {st_name}",
                        "key": f"{c_name} {d_name} {st_name}".lower(),
                    }
                )
    return out


def fallback_zenity(state: dict[str, Any]) -> int:
    exe = shutil.which("zenity")
    if not exe:
        return 1
    text = helper.build_tooltip(state, time.time()) + "\n\nДжерело: siren.pp.ua v3"
    subprocess.run([exe, "--info", "--title=Повітряна тривога", f"--text={text}"], check=False)
    return 0


def run_gtk4(args: argparse.Namespace) -> int:
    import gi

    gi.require_version("Gtk", "4.0")
    from gi.repository import Gdk, GLib, Gtk

    data_dir = pathlib.Path(args.data_dir)
    regions_list = flatten_regions(data_dir)

    css = b"""
    window {
        background-color: #181825;
        color: #cdd6f4;
    }
    .card {
        background-color: #232336;
        border-radius: 12px;
        padding: 12px;
    }
    .stat-card {
        background-color: #1e1e2e;
        border-radius: 10px;
        padding: 8px 10px;
    }
    .title {
        font-size: 16px;
        font-weight: 700;
        color: #cdd6f4;
    }
    .muted {
        font-size: 11px;
        color: #a6adc8;
    }
    .value {
        font-size: 13px;
        font-weight: 700;
        color: #cdd6f4;
    }
    .dot-clear { color: #22c55e; font-size: 20px; }
    .dot-yellow { color: #eab308; font-size: 20px; }
    .dot-red { color: #ef4444; font-size: 20px; }
    .dot-offline { color: #9ca3af; font-size: 20px; }
    .lvl-clear { color: #22c55e; font-size: 15px; font-weight: 700; }
    .lvl-yellow { color: #eab308; font-size: 15px; font-weight: 700; }
    .lvl-red { color: #ef4444; font-size: 15px; font-weight: 700; }
    .lvl-offline { color: #9ca3af; font-size: 15px; font-weight: 700; }
    .btn-red { color: #ef4444; }
    .btn-yellow { color: #eab308; }
    .btn-clear { color: #22c55e; }
    """

    provider = Gtk.CssProvider()
    provider.load_from_data(css)
    display = Gdk.Display.get_default()
    if display is not None:
        Gtk.StyleContext.add_provider_for_display(display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

    app = Gtk.Application(application_id="ua.airraid.popup")

    def on_activate(gtk_app: Gtk.Application) -> None:
        win = Gtk.ApplicationWindow(application=gtk_app, title="Повітряна тривога")
        win.set_default_size(430, -1)
        win.set_resizable(False)

        key_ctrl = Gtk.EventControllerKey()
        key_ctrl.connect("key-pressed", lambda _c, keyval, _kc, _st: win.close() if keyval == Gdk.KEY_Escape else False)
        win.add_controller(key_ctrl)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        root.set_margin_top(14)
        root.set_margin_bottom(14)
        root.set_margin_start(14)
        root.set_margin_end(14)
        win.set_child(root)

        # Header
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        title_lbl = Gtk.Label(label="Повітряна тривога")
        title_lbl.add_css_class("title")
        title_lbl.set_hexpand(True)
        title_lbl.set_xalign(0.0)
        refresh_btn = Gtk.Button(label="Оновити")
        close_btn = Gtk.Button(label="✕")
        close_btn.connect("clicked", lambda _b: win.close())
        header.append(title_lbl)
        header.append(refresh_btn)
        header.append(close_btn)
        root.append(header)

        # Status card
        status_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        status_card.add_css_class("card")
        status_top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        dot_lbl = Gtk.Label(label="●")
        status_titles = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        level_lbl = Gtk.Label(xalign=0.0, wrap=True)
        region_lbl = Gtk.Label(xalign=0.0, wrap=True)
        status_titles.append(level_lbl)
        status_titles.append(region_lbl)
        status_top.append(dot_lbl)
        status_top.append(status_titles)
        desc_lbl = Gtk.Label(xalign=0.0, wrap=True)
        desc_lbl.add_css_class("muted")
        meta_lbl = Gtk.Label(xalign=0.0, wrap=True)
        meta_lbl.add_css_class("value")
        threats_lbl = Gtk.Label(xalign=0.0, wrap=True)
        threats_lbl.add_css_class("muted")
        status_card.append(status_top)
        status_card.append(desc_lbl)
        status_card.append(meta_lbl)
        status_card.append(threats_lbl)
        root.append(status_card)

        # Summary row
        sum_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        sum_row.set_homogeneous(True)

        def make_stat(title: str) -> tuple[Gtk.Box, Gtk.Label]:
            b = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            b.add_css_class("stat-card")
            t = Gtk.Label(label=title, xalign=0.0)
            t.add_css_class("muted")
            v = Gtk.Label(label="0", xalign=0.0)
            v.add_css_class("value")
            b.append(t)
            b.append(v)
            return b, v

        red_box, red_val = make_stat("Червоний")
        red_val.add_css_class("lvl-red")
        yel_box, yel_val = make_stat("Жовтий")
        yel_val.add_css_class("lvl-yellow")
        upd_box, upd_val = make_stat("Оновлено")
        sum_row.append(red_box)
        sum_row.append(yel_box)
        sum_row.append(upd_box)
        root.append(sum_row)

        # Test buttons
        test_hdr = Gtk.Label(label="Перевірка сповіщення та звуку", xalign=0.0)
        test_hdr.add_css_class("muted")
        root.append(test_hdr)
        test_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        test_row.set_homogeneous(True)

        def run_test(kind: str) -> None:
            cmd = [
                sys.executable,
                str(SCRIPT_DIR / "ua_airraid_helper.py"),
                "test",
                "--kind",
                kind,
                "--region-id",
                args.region_id,
                "--data-dir",
                args.data_dir,
                "--critical-red",
                str(args.critical_red),
                "--sound-red",
                args.sound_red,
                "--sound-yellow",
                args.sound_yellow,
                "--sound-clear",
                args.sound_clear,
            ]
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

        btn_r = Gtk.Button(label="Тест: Червона")
        btn_r.add_css_class("btn-red")
        btn_r.connect("clicked", lambda _b: run_test("red"))
        btn_y = Gtk.Button(label="Тест: Жовта")
        btn_y.add_css_class("btn-yellow")
        btn_y.connect("clicked", lambda _b: run_test("yellow"))
        btn_c = Gtk.Button(label="Тест: Відбій")
        btn_c.add_css_class("btn-clear")
        btn_c.connect("clicked", lambda _b: run_test("clear"))
        test_row.append(btn_r)
        test_row.append(btn_y)
        test_row.append(btn_c)
        root.append(test_row)

        # Collapsible region picker
        picker_expander = Gtk.Expander(label="Змінити локацію (область / район / громада)")
        picker_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        picker_box.set_margin_top(6)
        search_entry = Gtk.SearchEntry(placeholder_text="Пошук: Бучанський, Київ, Львів…")
        picker_box.append(search_entry)

        scroll = Gtk.ScrolledWindow()
        scroll.set_min_content_height(210)
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        scroll.set_child(listbox)
        picker_box.append(scroll)
        picker_expander.set_child(picker_box)
        root.append(picker_expander)

        disclaimer = Gtk.Label(
            label="Джерело: siren.pp.ua v3. Не є заміною офіційних сирен чи повідомлень цивільного захисту.",
            xalign=0.0,
            wrap=True,
        )
        disclaimer.add_css_class("muted")
        root.append(disclaimer)

        def render_state() -> None:
            st = helper.read_json(helper.cache_dir() / "state.json") or {}
            now = time.time()
            level = st.get("level") or "offline"
            if level not in ("clear", "yellow", "red", "offline"):
                level = "offline"

            for cls in ("dot-clear", "dot-yellow", "dot-red", "dot-offline"):
                dot_lbl.remove_css_class(cls)
            for cls in ("lvl-clear", "lvl-yellow", "lvl-red", "lvl-offline"):
                level_lbl.remove_css_class(cls)
            dot_lbl.add_css_class(f"dot-{level}")
            level_lbl.add_css_class(f"lvl-{level}")

            level_lbl.set_label(helper.STATE_LABELS[level])
            reg_name = st.get("regionName") or "—"
            oblast = st.get("regionOblast") or ""
            region_lbl.set_label(f"{reg_name} · {oblast}" if oblast else reg_name)
            desc_lbl.set_label(st.get("error") if (level == "offline" and st.get("error")) else helper.STATE_DESCS[level])

            if level in ("red", "yellow") and st.get("startedAt"):
                s_ts = helper.format_ts_uk(st["startedAt"], now)
                dur = helper.format_duration_uk(max(0.0, now - float(st["startedAt"])))
                meta_lbl.set_label(f"Початок: {s_ts}  ·  Тривалість: {dur}")
                meta_lbl.set_visible(True)
            elif level == "clear" and st.get("lastAllClear"):
                meta_lbl.set_label(f"Останній відбій: {helper.format_ts_uk(st['lastAllClear'], now)}")
                meta_lbl.set_visible(True)
            else:
                meta_lbl.set_visible(False)

            types = st.get("types") or []
            if types:
                threats_lbl.set_label("Загрози: " + ", ".join(helper.THREAT_LABELS.get(t, t) for t in types))
                threats_lbl.set_visible(True)
            else:
                threats_lbl.set_visible(False)

            summary = st.get("summary") if isinstance(st.get("summary"), dict) else {}
            red_val.set_label(str(summary.get("redCount", 0)))
            yel_val.set_label(str(summary.get("yellowCount", 0)))
            upd_val.set_label(helper.format_ts_uk(st.get("lastCheckedAt"), now))

        def do_refresh(force_summary: bool = True) -> None:
            refresh_btn.set_sensitive(False)
            refresh_btn.set_label("…")

            def worker() -> None:
                cmd = [
                    sys.executable,
                    str(SCRIPT_DIR / "ua_airraid_helper.py"),
                    "poll",
                    "--region-id",
                    args.region_id,
                    "--data-dir",
                    args.data_dir,
                    "--notify",
                    str(args.notify),
                    "--critical-red",
                    str(args.critical_red),
                    "--sound",
                    str(args.sound),
                    "--sound-red",
                    args.sound_red,
                    "--sound-yellow",
                    args.sound_yellow,
                    "--sound-clear",
                    args.sound_clear,
                ]
                if force_summary:
                    cmd.append("--force-summary")
                subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)

                def done() -> bool:
                    render_state()
                    refresh_btn.set_sensitive(True)
                    refresh_btn.set_label("Оновити")
                    return False

                GLib.idle_add(done)

            threading.Thread(target=worker, daemon=True).start()

        refresh_btn.connect("clicked", lambda _b: do_refresh(True))

        def select_region(reg_id: str) -> None:
            subprocess.run(
                [sys.executable, str(SCRIPT_DIR / "ua_airraid_helper.py"), "set-region", "--region-id", reg_id],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            picker_expander.set_expanded(False)
            do_refresh(False)

        def populate_regions(query: str) -> None:
            child = listbox.get_first_child()
            while child is not None:
                nxt = child.get_next_sibling()
                listbox.remove(child)
                child = nxt

            q = query.strip().lower()
            shown = 0
            for item in regions_list:
                if q and q not in item["key"]:
                    continue
                btn = Gtk.Button()
                box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
                n_lbl = Gtk.Label(label=item["name"], xalign=0.0, wrap=True)
                sub_text = item["type"] + (f" · {item['sub']}" if item["sub"] else "")
                s_lbl = Gtk.Label(label=sub_text, xalign=0.0, wrap=True)
                s_lbl.add_css_class("muted")
                box.append(n_lbl)
                box.append(s_lbl)
                btn.set_child(box)
                reg_id = item["id"]
                btn.connect("clicked", lambda _b, rid=reg_id: select_region(rid))
                listbox.append(btn)
                shown += 1
                if shown >= 40:
                    break

        search_entry.connect("search-changed", lambda e: populate_regions(e.get_text()))
        populate_regions("")
        render_state()
        do_refresh(True)
        win.present()

    app.connect("activate", on_activate)
    try:
        return app.run(None)
    finally:
        clear_pid()


def main() -> int:
    parser = argparse.ArgumentParser(description="UA Air Raid Alert popup")
    parser.add_argument("--region-id", default="31")
    parser.add_argument("--data-dir", required=True)
    parser.add_argument("--notify", type=int, default=1)
    parser.add_argument("--critical-red", type=int, default=1)
    parser.add_argument("--sound", type=int, default=1)
    parser.add_argument("--sound-red", default="")
    parser.add_argument("--sound-yellow", default="")
    parser.add_argument("--sound-clear", default="")
    args = parser.parse_args()

    if toggle_existing_popup():
        return 0
    try:
        return run_gtk4(args)
    except Exception:
        state = helper.read_json(helper.cache_dir() / "state.json") or {}
        try:
            return fallback_zenity(state)
        finally:
            clear_pid()


if __name__ == "__main__":
    raise SystemExit(main())
