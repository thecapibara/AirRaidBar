#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

NOCTALIA_DEST="$XDG_DATA_HOME/noctalia/plugins/ua_airraid"
NOCTALIA_SCRIPT_DATA_DEST="$XDG_DATA_HOME/ua-airraid"
NOCTALIA_CONFIG_SCRIPTS="$XDG_CONFIG_HOME/noctalia/scripts"
DMS_LEGACY_DEST="$XDG_CONFIG_HOME/DankMaterialShell/plugins/uaAirRaid"
DMS_V2_DEST="$XDG_CONFIG_HOME/dms/plugins/uaAirRaid"
WAYBAR_DEST="$XDG_DATA_HOME/ua-airraid-waybar"
BAR_DEST="$XDG_DATA_HOME/ua-airraid-bar"
PLASMA6_DEST="$XDG_DATA_HOME/plasma/plasmoids/org.ua.airraid"
GNOME_UUID="ua-airraid@thecapibara.github.io"
GNOME_DEST="$XDG_DATA_HOME/gnome-shell/extensions/$GNOME_UUID"
TRAY_DEST="$XDG_DATA_HOME/ua-airraid-tray"
TRAY_BIN="$HOME/.local/bin/ua-airraid-tray"
TRAY_ICON_DEST="$XDG_DATA_HOME/icons/hicolor/scalable/apps/ua-airraid-clear.svg"
TRAY_DESKTOP_APP="$XDG_DATA_HOME/applications/ua-airraid-tray.desktop"
TRAY_DESKTOP_AUTO="$XDG_CONFIG_HOME/autostart/ua-airraid-tray.desktop"

MODE="auto"
USE_SYMLINK=0
UNINSTALL=0

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Cross-distro installer for UA Air Raid Alert widgets & tray indicators.

Options:
  --auto               Auto-detect installed shell(s) / DE (default)
  --noctalia           Install Noctalia Shell v5 plugin only
  --noctalia-scripted  Install Noctalia scripted bar widget only (pre-plugin builds)
  --dms                Install DankMaterialShell / Dux Shell plugin only
  --waybar             Install Waybar custom JSON module only
  --polybar            Install Polybar custom/script module (X11 / i3 / bspwm)
  --eww                Install Eww Yuck widget & SCSS styles
  --ironbar            Install Ironbar custom module & CSS
  --ashell             Install ashell CustomModule TOML config
  --plasma6, --kde     Install KDE Plasma 6 plasmoid only
  --gnome              Install GNOME Shell extension (45–48) only
  --tray               Install universal System Tray / AppIndicator applet only
  --all                Install all supported targets
  --symlink            Symlink source files instead of copying (for development)
  --uninstall          Remove installed plugin/widget files
  -h, --help           Show this help message
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --auto)              MODE="auto" ;;
        --noctalia)          MODE="noctalia" ;;
        --noctalia-scripted) MODE="noctalia-scripted" ;;
        --dms)               MODE="dms" ;;
        --waybar)            MODE="waybar" ;;
        --polybar)           MODE="polybar" ;;
        --eww)               MODE="eww" ;;
        --ironbar)           MODE="ironbar" ;;
        --ashell)            MODE="ashell" ;;
        --plasma6|--kde)     MODE="plasma6" ;;
        --gnome)             MODE="gnome" ;;
        --tray)              MODE="tray" ;;
        --all)               MODE="all" ;;
        --symlink)           USE_SYMLINK=1 ;;
        --uninstall)         UNINSTALL=1 ;;
        -h|--help)           usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

copy_or_link() {
    local src="$1"
    local dst="$2"
    if [ "$USE_SYMLINK" -eq 1 ]; then
        ln -sfn "$src" "$dst"
    else
        cp -a "$src" "$dst"
    fi
}

remove_dir() {
    local target="$1"
    if [ -e "$target" ] || [ -L "$target" ]; then
        rm -rf "$target"
        echo "Removed: $target"
    fi
}

detect_noctalia_assets_scripts() {
    local candidates=()
    if command -v systemctl >/dev/null 2>&1; then
        local exec_line
        exec_line="$(systemctl --user show -p ExecStart --value noctalia 2>/dev/null || true)"
        local bin_path
        bin_path="$(printf '%s\n' "$exec_line" | sed -n 's/.*path=\([^ ;]*\).*/\1/p')"
        if [ -n "$bin_path" ]; then
            local bdir
            bdir="$(dirname "$bin_path")"
            candidates+=("$bdir/assets/scripts" "$(dirname "$bdir")/assets/scripts" "$(dirname "$bdir")/share/noctalia/assets/scripts")
        fi
    fi
    if [ -d "$HOME/niri/noctalia/assets/scripts" ]; then
        candidates+=("$HOME/niri/noctalia/assets/scripts")
    fi
    candidates+=("/usr/local/share/noctalia/assets/scripts" "/usr/share/noctalia/assets/scripts")

    for d in "${candidates[@]}"; do
        if [ -d "$d" ] && [ -w "$d" ]; then
            printf '%s\n' "$d"
            return 0
        fi
    done
    return 1
}

install_shared_python_assets() {
    local dest="$1"
    mkdir -p "$dest/sounds"
    copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid_helper.py" "$dest/ua_airraid_helper.py"
    copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid_popup.py" "$dest/ua_airraid_popup.py"
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$dest/regions_snapshot.json"
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$dest/sounds/$s"
    done
    if [ "$USE_SYMLINK" -eq 0 ]; then
        chmod +x "$dest/ua_airraid_helper.py" "$dest/ua_airraid_popup.py"
    else
        [ -x "$SCRIPT_DIR/noctalia-scripted/ua_airraid_helper.py" ] || chmod +x "$SCRIPT_DIR/noctalia-scripted/ua_airraid_helper.py"
        [ -x "$SCRIPT_DIR/noctalia-scripted/ua_airraid_popup.py" ] || chmod +x "$SCRIPT_DIR/noctalia-scripted/ua_airraid_popup.py"
    fi
}

install_noctalia_scripted() {
    echo "Installing Noctalia scripted widget data -> $NOCTALIA_SCRIPT_DATA_DEST"
    rm -rf "$NOCTALIA_SCRIPT_DATA_DEST"
    install_shared_python_assets "$NOCTALIA_SCRIPT_DATA_DEST"

    mkdir -p "$NOCTALIA_CONFIG_SCRIPTS"
    copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid.lua" "$NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua"
    echo "Installed script -> $NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua"

    local assets_scripts=""
    if assets_scripts="$(detect_noctalia_assets_scripts)"; then
        copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid.lua" "$assets_scripts/ua_airraid.lua"
        echo "Installed script into Noctalia assets -> $assets_scripts/ua_airraid.lua"
    else
        echo "  NOTE: Could not find a writable Noctalia assets/scripts directory."
        echo "        You can still add it manually in ~/.config/noctalia/config.toml:"
        echo "        [widget.ua_airraid]"
        echo "        type = \"scripted\""
        echo "        script = \"$NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua\""
    fi

    echo ""
    echo "[Noctalia Scripted Widget] Done!"
    echo "  1) Open Settings -> Bar: default -> Add Widget -> 'UA Air Raid Alert'"
    echo "  2) Left click opens popup, middle click refreshes, right click opens Settings"
    echo ""
}

install_noctalia() {
    echo "Installing Noctalia v5 plugin -> $NOCTALIA_DEST"
    rm -rf "$NOCTALIA_DEST"
    mkdir -p "$NOCTALIA_DEST/translations" "$NOCTALIA_DEST/sounds"

    for f in plugin.toml lib.luau service.luau bar.luau panel.luau; do
        copy_or_link "$SCRIPT_DIR/noctalia/$f" "$NOCTALIA_DEST/$f"
    done
    copy_or_link "$SCRIPT_DIR/noctalia/translations/uk.json" "$NOCTALIA_DEST/translations/uk.json"
    copy_or_link "$SCRIPT_DIR/noctalia/translations/en.json" "$NOCTALIA_DEST/translations/en.json"
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$NOCTALIA_DEST/sounds/$s"
    done
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$NOCTALIA_DEST/regions_snapshot.json"

    echo ""
    echo "[Noctalia v5] Done!"
    echo "  1) Enable plugin: Settings -> Plugins -> 'UA Air Raid Alert'"
    echo "  2) Add widget to your bar in ~/.config/noctalia/config.toml (or settings.toml):"
    echo '     end = [ ..., "ua/airraid:bar", ... ]'
    echo "  3) Reload: noctalia msg config-reload"

    if command -v noctalia >/dev/null 2>&1; then
        if ! strings "$(command -v noctalia)" 2>/dev/null | grep -q "plugin_api"; then
            echo ""
            echo "  NOTE: Your current $(command -v noctalia) binary does not appear to have"
            echo "        plugin_api support compiled in (requires a Noctalia v5 build with plugins)."
        fi
    fi
    echo ""
}

install_dms_target() {
    local dest="$1"
    echo "Installing DMS plugin -> $dest"
    rm -rf "$dest"
    mkdir -p "$dest/sounds"

    for f in plugin.json AirRaidLogic.js AirRaidWidget.qml AirRaidPopout.qml AirRaidSettings.qml; do
        copy_or_link "$SCRIPT_DIR/dms/$f" "$dest/$f"
    done
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$dest/sounds/$s"
    done
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$dest/regions_snapshot.json"
}

install_dms() {
    local installed=0
    local v2_real=""
    local legacy_real=""
    if [ -d "$XDG_CONFIG_HOME/dms" ]; then
        install_dms_target "$DMS_V2_DEST"
        installed=1
        v2_real="$(realpath -m "$XDG_CONFIG_HOME/dms" 2>/dev/null || echo "$XDG_CONFIG_HOME/dms")"
    fi
    legacy_real="$(realpath -m "$XDG_CONFIG_HOME/DankMaterialShell" 2>/dev/null || echo "$XDG_CONFIG_HOME/DankMaterialShell")"
    if [ "$installed" -eq 0 ] || { [ "$v2_real" != "$legacy_real" ] && [ -d "$XDG_CONFIG_HOME/DankMaterialShell" ] && [ ! -L "$XDG_CONFIG_HOME/DankMaterialShell" ]; }; then
        install_dms_target "$DMS_LEGACY_DEST"
        installed=1
    fi

    echo ""
    echo "[DMS / DankMaterialShell] Done!"
    echo "  1) Enable plugin: DMS Settings -> Plugins -> 'UA Air Raid Alert'"
    echo "  2) Add 'UA Air Raid Alert' widget to DankBar"
    echo ""
}

install_waybar() {
    echo "Installing Waybar module -> $WAYBAR_DEST"
    rm -rf "$WAYBAR_DEST"
    install_shared_python_assets "$WAYBAR_DEST"
    copy_or_link "$SCRIPT_DIR/waybar/ua_airraid_waybar.py" "$WAYBAR_DEST/ua_airraid_waybar.py"
    copy_or_link "$SCRIPT_DIR/waybar/config.jsonc.snippet" "$WAYBAR_DEST/config.jsonc.snippet"
    copy_or_link "$SCRIPT_DIR/waybar/style.css" "$WAYBAR_DEST/style.css"
    if [ "$USE_SYMLINK" -eq 0 ]; then
        chmod +x "$WAYBAR_DEST/ua_airraid_waybar.py"
    else
        [ -x "$SCRIPT_DIR/waybar/ua_airraid_waybar.py" ] || chmod +x "$SCRIPT_DIR/waybar/ua_airraid_waybar.py"
    fi

    echo ""
    echo "[Waybar] Done!"
    echo "  1) Copy the module snippet from: $WAYBAR_DEST/config.jsonc.snippet"
    echo "     into ~/.config/waybar/config.jsonc and add \"custom/ua-airraid\" to modules-right"
    echo "  2) Import or copy styles from: $WAYBAR_DEST/style.css"
    echo "     into ~/.config/waybar/style.css"
    echo "  3) Reload Waybar: pkill -SIGUSR2 waybar"
    echo ""
}

install_bar_runner() {
    mkdir -p "$BAR_DEST"
    install_shared_python_assets "$BAR_DEST"
    copy_or_link "$SCRIPT_DIR/shared/ua_airraid_bar.py" "$BAR_DEST/ua_airraid_bar.py"
    if [ "$USE_SYMLINK" -eq 0 ]; then
        chmod +x "$BAR_DEST/ua_airraid_bar.py"
    else
        [ -x "$SCRIPT_DIR/shared/ua_airraid_bar.py" ] || chmod +x "$SCRIPT_DIR/shared/ua_airraid_bar.py"
    fi
}

install_polybar() {
    echo "Installing Polybar module -> $BAR_DEST/polybar"
    install_bar_runner
    mkdir -p "$BAR_DEST/polybar"
    copy_or_link "$SCRIPT_DIR/polybar/module.ini" "$BAR_DEST/polybar/module.ini"
    echo ""
    echo "[Polybar] Done!"
    echo "  1) Add to ~/.config/polybar/config.ini:"
    echo "     include-file = $BAR_DEST/polybar/module.ini"
    echo "  2) Add 'ua-airraid' to modules-right and restart Polybar"
    echo ""
}

install_eww() {
    echo "Installing Eww widget -> $BAR_DEST/eww"
    install_bar_runner
    mkdir -p "$BAR_DEST/eww"
    copy_or_link "$SCRIPT_DIR/eww/ua_airraid.yuck" "$BAR_DEST/eww/ua_airraid.yuck"
    copy_or_link "$SCRIPT_DIR/eww/ua_airraid.scss" "$BAR_DEST/eww/ua_airraid.scss"
    echo ""
    echo "[Eww] Done!"
    echo "  1) Include $BAR_DEST/eww/ua_airraid.yuck in ~/.config/eww/eww.yuck"
    echo "     and place (ua_airraid_widget) inside your bar widget"
    echo "  2) Import $BAR_DEST/eww/ua_airraid.scss in ~/.config/eww/eww.scss"
    echo ""
}

install_ironbar() {
    echo "Installing Ironbar module -> $BAR_DEST/ironbar"
    install_bar_runner
    mkdir -p "$BAR_DEST/ironbar"
    copy_or_link "$SCRIPT_DIR/ironbar/module.toml" "$BAR_DEST/ironbar/module.toml"
    copy_or_link "$SCRIPT_DIR/ironbar/style.css" "$BAR_DEST/ironbar/style.css"
    echo ""
    echo "[Ironbar] Done!"
    echo "  1) Copy [[end]] / [[end.bar]] from $BAR_DEST/ironbar/module.toml"
    echo "     into ~/.config/ironbar/config.toml"
    echo "  2) Copy styles from $BAR_DEST/ironbar/style.css into ~/.config/ironbar/style.css"
    echo ""
}

install_ashell() {
    echo "Installing ashell module -> $BAR_DEST/ashell"
    install_bar_runner
    mkdir -p "$BAR_DEST/ashell"
    copy_or_link "$SCRIPT_DIR/ashell/module.toml" "$BAR_DEST/ashell/module.toml"
    echo ""
    echo "[ashell] Done!"
    echo "  1) Add 'UAAirRaid' to [modules] in ~/.config/ashell/config.toml"
    echo "  2) Copy [[CustomModule]] and [CustomModule.icons] from $BAR_DEST/ashell/module.toml"
    echo ""
}

install_plasma6() {
    echo "Installing KDE Plasma 6 plasmoid -> $PLASMA6_DEST"
    rm -rf "$PLASMA6_DEST"
    mkdir -p "$PLASMA6_DEST/contents/config" "$PLASMA6_DEST/contents/ui" \
             "$PLASMA6_DEST/contents/code" "$PLASMA6_DEST/contents/data" \
             "$PLASMA6_DEST/contents/sounds"

    copy_or_link "$SCRIPT_DIR/plasma6/metadata.json" "$PLASMA6_DEST/metadata.json"
    copy_or_link "$SCRIPT_DIR/plasma6/contents/config/main.xml" "$PLASMA6_DEST/contents/config/main.xml"
    copy_or_link "$SCRIPT_DIR/plasma6/contents/config/config.qml" "$PLASMA6_DEST/contents/config/config.qml"
    copy_or_link "$SCRIPT_DIR/plasma6/contents/ui/main.qml" "$PLASMA6_DEST/contents/ui/main.qml"
    copy_or_link "$SCRIPT_DIR/plasma6/contents/ui/configGeneral.qml" "$PLASMA6_DEST/contents/ui/configGeneral.qml"
    copy_or_link "$SCRIPT_DIR/dms/AirRaidLogic.js" "$PLASMA6_DEST/contents/code/AirRaidLogic.js"
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$PLASMA6_DEST/contents/data/regions_snapshot.json"
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$PLASMA6_DEST/contents/sounds/$s"
    done

    echo ""
    echo "[KDE Plasma 6] Done!"
    echo "  1) Right-click your panel -> Enter Edit Mode -> Add Widgets -> 'UA Air Raid Alert'"
    echo "  2) Right-click widget -> Configure to pick your oblast / raion / hromada"
    echo ""
}

install_gnome() {
    echo "Installing GNOME Shell extension -> $GNOME_DEST"
    rm -rf "$GNOME_DEST"
    mkdir -p "$GNOME_DEST/schemas" "$GNOME_DEST/sounds"

    for f in metadata.json extension.js prefs.js logic.js stylesheet.css; do
        copy_or_link "$SCRIPT_DIR/gnome/$f" "$GNOME_DEST/$f"
    done
    copy_or_link "$SCRIPT_DIR/gnome/schemas/org.gnome.shell.extensions.ua-airraid.gschema.xml" \
                 "$GNOME_DEST/schemas/org.gnome.shell.extensions.ua-airraid.gschema.xml"
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$GNOME_DEST/regions_snapshot.json"
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$GNOME_DEST/sounds/$s"
    done

    if command -v glib-compile-schemas >/dev/null 2>&1; then
        glib-compile-schemas "$GNOME_DEST/schemas"
    else
        echo "  NOTE: glib-compile-schemas not found. Install glib2-devel / libglib2.0-bin and run:"
        echo "        glib-compile-schemas $GNOME_DEST/schemas"
    fi

    echo ""
    echo "[GNOME Shell] Done!"
    echo "  1) Log out and log back in (required on Wayland to discover new extensions)"
    echo "  2) Enable: gnome-extensions enable $GNOME_UUID"
    echo "  3) Configure: gnome-extensions prefs $GNOME_UUID"
    echo ""
}

install_tray() {
    echo "Installing System Tray / AppIndicator applet -> $TRAY_DEST"
    rm -rf "$TRAY_DEST"
    install_shared_python_assets "$TRAY_DEST"
    mkdir -p "$TRAY_DEST/icons" "$HOME/.local/bin" "$(dirname "$TRAY_ICON_DEST")" \
             "$(dirname "$TRAY_DESKTOP_APP")" "$(dirname "$TRAY_DESKTOP_AUTO")"

    copy_or_link "$SCRIPT_DIR/tray/ua_airraid_tray.py" "$TRAY_DEST/ua_airraid_tray.py"
    if [ "$USE_SYMLINK" -eq 0 ]; then
        chmod +x "$TRAY_DEST/ua_airraid_tray.py"
    else
        [ -x "$SCRIPT_DIR/tray/ua_airraid_tray.py" ] || chmod +x "$SCRIPT_DIR/tray/ua_airraid_tray.py"
    fi
    for ic in clear yellow red offline; do
        copy_or_link "$SCRIPT_DIR/tray/icons/ua-airraid-$ic.svg" "$TRAY_DEST/icons/ua-airraid-$ic.svg"
    done
    copy_or_link "$SCRIPT_DIR/tray/icons/ua-airraid-clear.svg" "$TRAY_ICON_DEST"

    ln -sfn "$TRAY_DEST/ua_airraid_tray.py" "$TRAY_BIN"
    sed "s|^Exec=ua-airraid-tray$|Exec=$TRAY_BIN|" "$SCRIPT_DIR/tray/ua-airraid-tray.desktop" > "$TRAY_DESKTOP_APP"
    cp -f "$TRAY_DESKTOP_APP" "$TRAY_DESKTOP_AUTO"

    echo ""
    echo "[System Tray / AppIndicator] Done!"
    echo "  1) Run: ua-airraid-tray (or re-login for autostart)"
    echo "  2) Launcher entry: $TRAY_DESKTOP_APP"
    echo "  3) Autostart entry: $TRAY_DESKTOP_AUTO"
    echo ""
}

if [ "$UNINSTALL" -eq 1 ]; then
    case "$MODE" in
        noctalia) remove_dir "$NOCTALIA_DEST" ;;
        noctalia-scripted)
            remove_dir "$NOCTALIA_SCRIPT_DATA_DEST"
            remove_dir "$NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua"
            local_assets="$(detect_noctalia_assets_scripts || true)"
            [ -n "$local_assets" ] && remove_dir "$local_assets/ua_airraid.lua"
            ;;
        dms)
            remove_dir "$DMS_LEGACY_DEST"
            remove_dir "$DMS_V2_DEST"
            ;;
        waybar)
            remove_dir "$WAYBAR_DEST"
            ;;
        polybar)
            remove_dir "$BAR_DEST/polybar"
            ;;
        eww)
            remove_dir "$BAR_DEST/eww"
            ;;
        ironbar)
            remove_dir "$BAR_DEST/ironbar"
            ;;
        ashell)
            remove_dir "$BAR_DEST/ashell"
            ;;
        plasma6)
            remove_dir "$PLASMA6_DEST"
            ;;
        gnome)
            remove_dir "$GNOME_DEST"
            ;;
        tray)
            remove_dir "$TRAY_DEST"
            remove_dir "$TRAY_BIN"
            remove_dir "$TRAY_ICON_DEST"
            remove_dir "$TRAY_DESKTOP_APP"
            remove_dir "$TRAY_DESKTOP_AUTO"
            ;;
        all|auto)
            remove_dir "$NOCTALIA_DEST"
            remove_dir "$NOCTALIA_SCRIPT_DATA_DEST"
            remove_dir "$NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua"
            local_assets="$(detect_noctalia_assets_scripts || true)"
            [ -n "$local_assets" ] && remove_dir "$local_assets/ua_airraid.lua"
            remove_dir "$DMS_LEGACY_DEST"
            remove_dir "$DMS_V2_DEST"
            remove_dir "$WAYBAR_DEST"
            remove_dir "$BAR_DEST"
            remove_dir "$PLASMA6_DEST"
            remove_dir "$GNOME_DEST"
            remove_dir "$TRAY_DEST"
            remove_dir "$TRAY_BIN"
            remove_dir "$TRAY_ICON_DEST"
            remove_dir "$TRAY_DESKTOP_APP"
            remove_dir "$TRAY_DESKTOP_AUTO"
            ;;
    esac
    exit 0
fi

HAS_NOCTALIA=0
HAS_NOCTALIA_PLUGINS=0
HAS_DMS=0
HAS_WAYBAR=0
HAS_POLYBAR=0
HAS_EWW=0
HAS_IRONBAR=0
HAS_ASHELL=0
HAS_PLASMA6=0
HAS_GNOME=0
HAS_TRAY_DE=0
DESKTOP_LC="$(printf '%s' "${XDG_CURRENT_DESKTOP:-}" | tr '[:upper:]' '[:lower:]')"

if command -v noctalia >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/noctalia" ] || [ -d "$XDG_DATA_HOME/noctalia" ]; then
    HAS_NOCTALIA=1
    NOCTALIA_BIN=""
    if command -v systemctl >/dev/null 2>&1; then
        NOCTALIA_BIN="$(systemctl --user show -p ExecStart --value noctalia 2>/dev/null | sed -n 's/.*path=\([^ ;]*\).*/\1/p' || true)"
    fi
    [ -z "$NOCTALIA_BIN" ] && NOCTALIA_BIN="$(command -v noctalia 2>/dev/null || true)"
    if [ -n "$NOCTALIA_BIN" ] && strings "$NOCTALIA_BIN" 2>/dev/null | grep -q "plugin_api"; then
        HAS_NOCTALIA_PLUGINS=1
    fi
fi
if command -v dms >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/DankMaterialShell" ] || [ -d "$XDG_CONFIG_HOME/dms" ] || [ -d "/usr/local/share/quickshell/dms" ] || [ -d "/usr/share/quickshell/dms" ]; then
    HAS_DMS=1
fi
if command -v waybar >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/waybar" ]; then
    HAS_WAYBAR=1
fi
if command -v polybar >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/polybar" ]; then
    HAS_POLYBAR=1
fi
if command -v eww >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/eww" ]; then
    HAS_EWW=1
fi
if command -v ironbar >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/ironbar" ]; then
    HAS_IRONBAR=1
fi
if command -v ashell >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/ashell" ]; then
    HAS_ASHELL=1
fi
if command -v plasmashell >/dev/null 2>&1 || printf '%s' "$DESKTOP_LC" | grep -q 'kde'; then
    HAS_PLASMA6=1
fi
if command -v gnome-shell >/dev/null 2>&1 || printf '%s' "$DESKTOP_LC" | grep -q 'gnome'; then
    HAS_GNOME=1
fi
if printf '%s' "$DESKTOP_LC" | grep -qE 'cinnamon|xfce|mate|lxqt|budgie'; then
    HAS_TRAY_DE=1
fi

case "$MODE" in
    noctalia)          install_noctalia ;;
    noctalia-scripted) install_noctalia_scripted ;;
    dms)               install_dms ;;
    waybar)            install_waybar ;;
    polybar)           install_polybar ;;
    eww)               install_eww ;;
    ironbar)           install_ironbar ;;
    ashell)            install_ashell ;;
    plasma6)           install_plasma6 ;;
    gnome)             install_gnome ;;
    tray)              install_tray ;;
    all)
        install_noctalia
        install_noctalia_scripted
        install_dms
        install_waybar
        install_polybar
        install_eww
        install_ironbar
        install_ashell
        install_plasma6
        install_gnome
        install_tray
        ;;
    auto)
        if [ "$HAS_NOCTALIA" -eq 0 ] && [ "$HAS_DMS" -eq 0 ] && [ "$HAS_WAYBAR" -eq 0 ] && [ "$HAS_POLYBAR" -eq 0 ] && [ "$HAS_EWW" -eq 0 ] && [ "$HAS_IRONBAR" -eq 0 ] && [ "$HAS_ASHELL" -eq 0 ] && [ "$HAS_PLASMA6" -eq 0 ] && [ "$HAS_GNOME" -eq 0 ] && [ "$HAS_TRAY_DE" -eq 0 ]; then
            echo "No supported shell or DE was auto-detected. Use --noctalia, --noctalia-scripted, --dms, --waybar, --polybar, --eww, --ironbar, --ashell, --plasma6, --gnome, --tray, or --all." >&2
            exit 1
        fi
        if [ "$HAS_NOCTALIA" -eq 1 ]; then
            if [ "$HAS_NOCTALIA_PLUGINS" -eq 1 ]; then
                install_noctalia
            else
                install_noctalia_scripted
            fi
        fi
        [ "$HAS_DMS" -eq 1 ] && install_dms
        [ "$HAS_WAYBAR" -eq 1 ] && install_waybar
        [ "$HAS_POLYBAR" -eq 1 ] && install_polybar
        [ "$HAS_EWW" -eq 1 ] && install_eww
        [ "$HAS_IRONBAR" -eq 1 ] && install_ironbar
        [ "$HAS_ASHELL" -eq 1 ] && install_ashell
        [ "$HAS_PLASMA6" -eq 1 ] && install_plasma6
        [ "$HAS_GNOME" -eq 1 ] && install_gnome
        [ "$HAS_TRAY_DE" -eq 1 ] && install_tray
        ;;
esac
