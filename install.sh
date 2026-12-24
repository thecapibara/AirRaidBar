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

MODE="auto"
USE_SYMLINK=0
UNINSTALL=0

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Cross-distro installer for UA Air Raid Alert widgets (Niri: Noctalia v5 & DMS).

Options:
  --auto               Auto-detect installed shell(s) (default)
  --noctalia           Install Noctalia Shell v5 plugin only
  --noctalia-scripted  Install Noctalia scripted bar widget only (for pre-plugin builds)
  --dms                Install DankMaterialShell / Dux Shell plugin only
  --all                Install Noctalia (plugin + scripted) and DMS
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

install_noctalia_scripted() {
    echo "Installing Noctalia scripted widget data -> $NOCTALIA_SCRIPT_DATA_DEST"
    rm -rf "$NOCTALIA_SCRIPT_DATA_DEST"
    mkdir -p "$NOCTALIA_SCRIPT_DATA_DEST/sounds"

    copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid_helper.py" "$NOCTALIA_SCRIPT_DATA_DEST/ua_airraid_helper.py"
    copy_or_link "$SCRIPT_DIR/noctalia-scripted/ua_airraid_popup.py" "$NOCTALIA_SCRIPT_DATA_DEST/ua_airraid_popup.py"
    copy_or_link "$SCRIPT_DIR/shared/regions_snapshot.json" "$NOCTALIA_SCRIPT_DATA_DEST/regions_snapshot.json"
    for s in alert_red.wav alert_yellow.wav all_clear.wav; do
        copy_or_link "$SCRIPT_DIR/shared/sounds/$s" "$NOCTALIA_SCRIPT_DATA_DEST/sounds/$s"
    done
    if [ "$USE_SYMLINK" -eq 0 ]; then
        chmod +x "$NOCTALIA_SCRIPT_DATA_DEST/ua_airraid_helper.py" "$NOCTALIA_SCRIPT_DATA_DEST/ua_airraid_popup.py"
    fi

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
    if [ -d "$XDG_CONFIG_HOME/dms" ]; then
        install_dms_target "$DMS_V2_DEST"
        installed=1
    fi
    if [ -d "$XDG_CONFIG_HOME/DankMaterialShell" ] || [ -d "/usr/local/share/quickshell/dms" ] || [ -d "/usr/share/quickshell/dms" ] || [ "$installed" -eq 0 ]; then
        install_dms_target "$DMS_LEGACY_DEST"
        installed=1
    fi

    echo ""
    echo "[DMS / DankMaterialShell] Done!"
    echo "  1) Enable plugin: DMS Settings -> Plugins -> 'UA Air Raid Alert'"
    echo "  2) Add 'UA Air Raid Alert' widget to DankBar"
    echo "  3) Optional tools for notifications/sound on minimal installs:"
    echo "     - Ubuntu/Mint:  sudo apt install libnotify-bin pipewire-bin (or pulseaudio-utils)"
    echo "     - Fedora/RHEL:  sudo dnf install libnotify pipewire-utils (or pulseaudio-utils)"
    echo "     - Arch:         sudo pacman -S libnotify pipewire (or libpulse)"
    echo "     - openSUSE:     sudo zypper install libnotify-tools pipewire-tools"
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
        all|auto)
            remove_dir "$NOCTALIA_DEST"
            remove_dir "$NOCTALIA_SCRIPT_DATA_DEST"
            remove_dir "$NOCTALIA_CONFIG_SCRIPTS/ua_airraid.lua"
            local_assets="$(detect_noctalia_assets_scripts || true)"
            [ -n "$local_assets" ] && remove_dir "$local_assets/ua_airraid.lua"
            remove_dir "$DMS_LEGACY_DEST"
            remove_dir "$DMS_V2_DEST"
            ;;
    esac
    exit 0
fi

HAS_NOCTALIA=0
HAS_NOCTALIA_PLUGINS=0
HAS_DMS=0

if command -v noctalia >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/noctalia" ] || [ -d "$XDG_DATA_HOME/noctalia" ]; then
    HAS_NOCTALIA=1
    NOCTALIA_BIN=""
    if command -v systemctl >/dev/null 2>&1; then
        NOCTALIA_BIN="$(systemctl --user show -p ExecStart --value noctalia 2>/dev/null | sed -n 's/.*path=\([^ ;]*\).*/\1/p')"
    fi
    [ -z "$NOCTALIA_BIN" ] && NOCTALIA_BIN="$(command -v noctalia 2>/dev/null || true)"
    if [ -n "$NOCTALIA_BIN" ] && strings "$NOCTALIA_BIN" 2>/dev/null | grep -q "plugin_api"; then
        HAS_NOCTALIA_PLUGINS=1
    fi
fi
if command -v dms >/dev/null 2>&1 || [ -d "$XDG_CONFIG_HOME/DankMaterialShell" ] || [ -d "$XDG_CONFIG_HOME/dms" ] || [ -d "/usr/local/share/quickshell/dms" ] || [ -d "/usr/share/quickshell/dms" ]; then
    HAS_DMS=1
fi

case "$MODE" in
    noctalia)
        install_noctalia
        ;;
    noctalia-scripted)
        install_noctalia_scripted
        ;;
    dms)
        install_dms
        ;;
    all)
        install_noctalia
        install_noctalia_scripted
        install_dms
        ;;
    auto)
        if [ "$HAS_NOCTALIA" -eq 0 ] && [ "$HAS_DMS" -eq 0 ]; then
            echo "Neither Noctalia nor DMS was auto-detected. Use --noctalia, --noctalia-scripted, --dms, or --all." >&2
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
        ;;
esac
