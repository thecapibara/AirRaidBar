import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Services
import qs.Modules.Plugins
import "./AirRaidLogic.js" as Logic

PluginComponent {
    id: root

    readonly property string apiBase: "https://siren.pp.ua/api/v3"

    // Reactive settings from DMS PluginSettings
    readonly property string regionId: (pluginData.regionId !== undefined && String(pluginData.regionId).trim() !== "") ? String(pluginData.regionId).trim() : "31"
    readonly property string configuredRegionName: pluginData.regionName || "м. Київ"
    readonly property string regionOblast: pluginData.regionOblast || ""
    readonly property int pollIntervalSec: {
        const v = Number(pluginData.pollInterval);
        if (isNaN(v) || v < 10)
            return 15;
        return Math.min(60, Math.round(v));
    }
    readonly property bool showDuration: pluginData.showDuration === true
    readonly property bool notifyEnabled: pluginData.notifyEnabled !== false
    readonly property bool soundEnabled: pluginData.soundEnabled !== false
    readonly property string soundRedPath: pluginData.soundRedPath || ""
    readonly property string soundYellowPath: pluginData.soundYellowPath || ""
    readonly property string soundClearPath: pluginData.soundClearPath || ""

    // State
    property string alertLevel: "offline"
    property bool loading: true
    property string regionName: configuredRegionName
    property var alertTypes: []
    property double startedAtMs: 0
    property double lastUpdateMs: 0
    property double lastAllClearMs: 0
    property double lastCheckedMs: 0
    property double nowMs: Date.now()
    property string errorText: ""
    property int redCount: 0
    property int yellowCount: 0
    property int totalAreas: 0

    property bool _initialized: false
    property string _lastStableLevel: ""
    property string _lastRegionId: ""
    property string _lastEtag: ""
    property double _lastSummaryMs: 0
    property bool _fetching: false
    property bool _summaryFetching: false

    readonly property color statusColor: Logic.COLORS[alertLevel] || Logic.COLORS.offline
    readonly property bool isAlertActive: alertLevel === "red" || alertLevel === "yellow"
    readonly property string durationText: (isAlertActive && startedAtMs > 0) ? Logic.formatDurationUk(Math.max(0, nowMs - startedAtMs)) : ""

    function localFilePath(urlObj) {
        const s = String(urlObj || "");
        if (s.startsWith("file://"))
            return decodeURIComponent(s.slice(7));
        return s;
    }

    function playSound(soundKey, force) {
        if (!force && !soundEnabled)
            return;
        let custom = "";
        let fallback = "sounds/all_clear.wav";
        if (soundKey === "red") {
            custom = soundRedPath.trim();
            fallback = "sounds/alert_red.wav";
        } else if (soundKey === "yellow") {
            custom = soundYellowPath.trim();
            fallback = "sounds/alert_yellow.wav";
        } else {
            custom = soundClearPath.trim();
        }
        const fallbackPath = localFilePath(Qt.resolvedUrl(fallback));
        soundProcess.command = ["sh", "-c", Logic.SOUND_PLAY_SH, "_", custom, fallbackPath];
        soundProcess.running = true;
    }

    function sendNotification(title, body, urgency, force, kind) {
        if (!force && !notifyEnabled)
            return;
        if (typeof ToastService !== "undefined" && ToastService) {
            if (urgency === "critical" || kind === "red")
                ToastService.showError(title, body, "", "ua-airraid");
            else if (kind === "yellow" || alertLevel === "yellow")
                ToastService.showWarning(title, body, "", "ua-airraid");
            else
                ToastService.showInfo(title, body, "", "ua-airraid");
        }
        const shCmd = 'command -v notify-send >/dev/null 2>&1 && notify-send -u "$1" -a "UA Air Raid Alert" "$2" "$3" || true';
        notifyProcess.command = ["sh", "-c", shCmd, "_", urgency || "normal", title, body];
        notifyProcess.running = true;
    }

    function testSignal(soundKey) {
        const info = Logic.buildTestNotification(soundKey, regionName);
        playSound(soundKey, true);
        sendNotification(info.title, info.body, info.urgency, true, soundKey);
    }

    function pollAlert(force) {
        if (_fetching && !force)
            return;
        _fetching = true;
        const requestedRegion = regionId;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", apiBase + "/alerts/" + encodeURIComponent(requestedRegion));
        xhr.setRequestHeader("Accept", "application/json");
        if (!force && _lastEtag.length > 0 && alertLevel !== "offline" && _lastStableLevel !== "")
            xhr.setRequestHeader("If-None-Match", _lastEtag);
        xhr.timeout = 10000;
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            _fetching = false;
            if (requestedRegion !== regionId)
                return;

            nowMs = Date.now();
            if (xhr.status === 304) {
                if (_lastStableLevel)
                    alertLevel = _lastStableLevel;
                loading = false;
                errorText = "";
                lastCheckedMs = nowMs;
                return;
            }
            if (xhr.status !== 200) {
                _lastEtag = "";
                loading = false;
                alertLevel = "offline";
                errorText = xhr.status > 0 ? ("HTTP " + xhr.status) : "Немає з'єднання";
                return;
            }

            const etag = xhr.getResponseHeader("ETag");
            if (etag)
                _lastEtag = etag;

            let parsed = null;
            try {
                const decoded = JSON.parse(xhr.responseText);
                parsed = Logic.parseRegionStatus(decoded, configuredRegionName);
            } catch (e) {
                parsed = null;
            }

            if (!parsed) {
                loading = false;
                alertLevel = "offline";
                errorText = "Некоректна відповідь API";
                return;
            }

            const prevStable = _lastStableLevel;
            const prevStarted = startedAtMs;

            loading = false;
            errorText = "";
            lastCheckedMs = nowMs;
            regionName = parsed.regionName || configuredRegionName;
            alertTypes = parsed.types;
            startedAtMs = parsed.startedAtMs;
            lastUpdateMs = parsed.lastUpdateMs;
            alertLevel = parsed.level;

            if (parsed.level === "clear" && parsed.lastUpdateMs > 0)
                lastAllClearMs = parsed.lastUpdateMs;

            if (!_initialized) {
                _initialized = true;
                _lastStableLevel = parsed.level;
            } else if (prevStable && prevStable !== parsed.level) {
                const durMs = (parsed.level === "clear" && prevStarted > 0) ? Math.max(0, nowMs - prevStarted) : 0;
                if (parsed.level === "clear")
                    lastAllClearMs = parsed.lastUpdateMs || nowMs;
                _lastStableLevel = parsed.level;
                const tr = Logic.classifyTransition(prevStable, parsed.level, regionName, durMs);
                if (tr.shouldNotify) {
                    sendNotification(tr.title, tr.body, tr.urgency, false, tr.soundKey);
                    playSound(tr.soundKey, false);
                }
            } else {
                _lastStableLevel = parsed.level;
            }
        };
        xhr.send();
    }

    function pollSummary(force) {
        if (_summaryFetching)
            return;
        const now = Date.now();
        if (!force && _lastSummaryMs > 0 && (now - _lastSummaryMs) < 60000)
            return;
        _summaryFetching = true;
        _lastSummaryMs = now;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", apiBase + "/alerts");
        xhr.setRequestHeader("Accept", "application/json");
        xhr.timeout = 10000;
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            _summaryFetching = false;
            if (xhr.status !== 200)
                return;
            try {
                const decoded = JSON.parse(xhr.responseText);
                const summary = Logic.parseNationwideSummary(decoded);
                if (summary) {
                    redCount = summary.redCount;
                    yellowCount = summary.yellowCount;
                    totalAreas = summary.totalAreas;
                }
            } catch (e) {}
        };
        xhr.send();
    }

    function refreshAll() {
        pollAlert(true);
        pollSummary(true);
    }

    function setRegion(id, name, oblast) {
        if (typeof pluginService !== "undefined" && pluginService && pluginService.savePluginData) {
            pluginService.savePluginData("uaAirRaid", "regionName", String(name || ""));
            pluginService.savePluginData("uaAirRaid", "regionOblast", String(oblast || ""));
            pluginService.savePluginData("uaAirRaid", "regionId", String(id || "31"));
        }
    }

    onRegionIdChanged: {
        if (_lastRegionId !== regionId) {
            _lastRegionId = regionId;
            _initialized = false;
            _lastStableLevel = "";
            _lastEtag = "";
            loading = true;
            alertTypes = [];
            startedAtMs = 0;
            lastAllClearMs = 0;
            regionName = configuredRegionName;
            pollAlert(true);
        }
    }

    Component.onCompleted: {
        _lastRegionId = regionId;
        refreshAll();
    }

    Process {
        id: soundProcess
        running: false
    }

    Process {
        id: notifyProcess
        running: false
    }

    Timer {
        interval: root.pollIntervalSec * 1000
        repeat: true
        running: true
        onTriggered: {
            root.pollAlert(false);
            root.pollSummary(false);
        }
    }

    // Local-only timer for smooth duration updates without extra API requests
    Timer {
        interval: 30000
        repeat: true
        running: root.isAlertActive
        onTriggered: root.nowMs = Date.now()
    }

    popoutWidth: 380

    popoutContent: Component {
        AirRaidPopout {
            widget: root
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            Rectangle {
                width: 12
                height: 12
                radius: 6
                color: root.statusColor
                anchors.verticalCenter: parent.verticalCenter

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.alertLevel === "red"
                    NumberAnimation { from: 1.0; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
                onColorChanged: opacity = 1.0
            }

            StyledText {
                visible: root.showDuration && root.durationText !== ""
                text: root.durationText
                color: root.statusColor
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            Rectangle {
                width: 12
                height: 12
                radius: 6
                color: root.statusColor
                anchors.horizontalCenter: parent.horizontalCenter

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.alertLevel === "red"
                    NumberAnimation { from: 1.0; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
                onColorChanged: opacity = 1.0
            }

            StyledText {
                visible: root.showDuration && root.durationText !== ""
                text: root.durationText
                color: root.statusColor
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
