import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import "../code/AirRaidLogic.js" as Logic

PlasmoidItem {
    id: root

    readonly property string apiBase: "https://siren.pp.ua/api/v3"

    property string regionId: String(Plasmoid.configuration.regionId || "31")
    property string _apiRegionName: ""
    readonly property string regionName: String(Plasmoid.configuration.regionName || _apiRegionName || "м. Київ")
    property string regionOblast: String(Plasmoid.configuration.regionOblast || "")
    property int pollInterval: Math.max(10, Math.min(60, Number(Plasmoid.configuration.pollInterval) || 15))
    property bool showDuration: Boolean(Plasmoid.configuration.showDuration)
    property bool notifyEnabled: Boolean(Plasmoid.configuration.notifyEnabled)
    property bool soundEnabled: Boolean(Plasmoid.configuration.soundEnabled)
    property string soundRedPath: String(Plasmoid.configuration.soundRedPath || "")
    property string soundYellowPath: String(Plasmoid.configuration.soundYellowPath || "")
    property string soundClearPath: String(Plasmoid.configuration.soundClearPath || "")

    property string level: "offline"
    property bool loading: true
    property var activeTypes: []
    property double startedAtMs: 0
    property double lastUpdateMs: 0
    property double lastAllClearMs: 0
    property double lastCheckedMs: 0
    property double nowMs: Date.now()
    property string errorMessage: ""
    property int redCount: -1
    property int yellowCount: -1

    property bool _initialized: false
    property string _lastStableLevel: ""
    property string _etag: ""
    property double _lastSummaryMs: 0
    property string _activeRegionId: ""
    property int _reqToken: 0
    property bool pickerOpen: false
    property var allRegions: []
    property var filteredRegions: []

    readonly property string dotColor: Logic.COLORS[level] || Logic.COLORS.offline
    readonly property string durationText: (level === "yellow" || level === "red") && startedAtMs > 0
        ? Logic.formatDurationUk(nowMs - startedAtMs)
        : ""
    readonly property string displayRegion: regionName || ("ID " + regionId)

    Plasmoid.title: "UA Air Raid Alert"
    Plasmoid.status: (level === "red" || level === "yellow")
        ? PlasmaCore.Types.NeedsAttentionStatus
        : PlasmaCore.Types.ActiveStatus

    toolTipMainText: "UA Air Raid Alert — " + displayRegion
    toolTipSubText: {
        var line = Logic.levelLabelUk(level, loading);
        if (durationText)
            line += " (" + durationText + ")";
        if (activeTypes.length > 0)
            line += "\n" + Logic.formatThreatsUk(activeTypes);
        if (redCount >= 0 || yellowCount >= 0)
            line += "\nУкраїна: червоних " + Math.max(0, redCount) + ", жовтих " + Math.max(0, yellowCount);
        return line;
    }

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        property int _cmdSeq: 0
        onNewData: function(sourceName, _data) {
            disconnectSource(sourceName);
        }
        function run(cmd) {
            connectSource(cmd + " # " + (++_cmdSeq));
        }
    }

    Plasma5Support.DataSource {
        id: regionsReader
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
            var raw = data && data["stdout"] ? String(data["stdout"]) : "";
            if (!raw)
                return;
            try {
                var parsed = JSON.parse(raw);
                root.allRegions = Logic.flattenRegions(parsed);
                root.updateRegionFilter("");
            } catch (_e) {}
        }
    }

    function ensureRegionsLoaded() {
        if (allRegions.length > 0)
            return;
        var filePath = decodeURIComponent(Qt.resolvedUrl("../data/regions_snapshot.json").toString().replace(/^file:\/\//, ""));
        regionsReader.connectSource("cat " + shellQuote(filePath));
    }

    function updateRegionFilter(query) {
        var q = String(query || "").trim().toLowerCase();
        var out = [];
        for (var i = 0; i < allRegions.length; i++) {
            var item = allRegions[i];
            if (!q || item.searchKey.indexOf(q) !== -1 || item.id === q) {
                out.push(item);
                if (out.length >= 25)
                    break;
            }
        }
        filteredRegions = out;
    }

    function shellQuote(str) {
        return "'" + String(str).replace(/'/g, "'\\''") + "'";
    }

    function defaultSoundFile(key) {
        var file = "all_clear.wav";
        if (key === "red")
            file = "alert_red.wav";
        else if (key === "yellow")
            file = "alert_yellow.wav";
        var url = Qt.resolvedUrl("../sounds/" + file).toString();
        return url.replace(/^file:\/\//, "");
    }

    function customSoundPath(key) {
        if (key === "red")
            return soundRedPath;
        if (key === "yellow")
            return soundYellowPath;
        return soundClearPath;
    }

    function playSound(key) {
        var c = customSoundPath(key) || "";
        var d = defaultSoundFile(key);
        executable.run("sh -c " + shellQuote(Logic.SOUND_PLAY_SH) + " _ " + shellQuote(c) + " " + shellQuote(d));
    }

    function sendNotification(title, body, urgency) {
        var u = urgency === "critical" ? "critical" : "normal";
        executable.run(
            "command -v notify-send >/dev/null 2>&1 && notify-send -u "
            + shellQuote(u) + " -a " + shellQuote("UA Air Raid Alert")
            + " " + shellQuote(title) + " " + shellQuote(body)
        );
    }

    function triggerTest(kind) {
        var t = Logic.buildTestNotification(kind, displayRegion);
        sendNotification(t.title, t.body, t.urgency);
        playSound(t.soundKey);
    }

    function applyParsedStatus(parsed) {
        var now = Date.now();
        var prevStable = _lastStableLevel;
        var prevStarted = startedAtMs;

        level = parsed.level;
        loading = false;
        errorMessage = "";
        activeTypes = parsed.types || [];
        startedAtMs = parsed.startedAtMs || 0;
        lastUpdateMs = parsed.lastUpdateMs || 0;
        lastCheckedMs = now;
        nowMs = now;

        if (parsed.regionName)
            _apiRegionName = parsed.regionName;

        if (!_initialized) {
            _initialized = true;
            _lastStableLevel = parsed.level;
            if (parsed.level === "clear")
                lastAllClearMs = parsed.lastUpdateMs || now;
            return;
        }

        if (parsed.level === "clear" && prevStable !== "clear") {
            lastAllClearMs = parsed.lastUpdateMs || now;
        }

        if (prevStable && prevStable !== parsed.level) {
            var durMs = (prevStable !== "clear" && prevStarted > 0) ? (now - prevStarted) : 0;
            var tr = Logic.classifyTransition(prevStable, parsed.level, displayRegion, durMs);
            if (tr.shouldNotify) {
                if (notifyEnabled)
                    sendNotification(tr.title, tr.body, tr.urgency);
                if (soundEnabled)
                    playSound(tr.soundKey);
            }
        }
        _lastStableLevel = parsed.level;
    }

    function fetchSummary(force) {
        var now = Date.now();
        if (!force && _lastSummaryMs > 0 && (now - _lastSummaryMs) < 60000)
            return;
        _lastSummaryMs = now;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", apiBase + "/alerts");
        xhr.timeout = 10000;
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    var arr = JSON.parse(xhr.responseText);
                    var sum = Logic.parseNationwideSummary(arr);
                    if (sum) {
                        redCount = sum.redCount;
                        yellowCount = sum.yellowCount;
                    }
                } catch (_e) {}
            }
        };
        xhr.send();
    }

    function refresh(forceSummary) {
        var rid = String(regionId || "31").trim();
        if (!rid)
            rid = "31";

        if (_activeRegionId !== rid) {
            _activeRegionId = rid;
            _apiRegionName = "";
            _initialized = false;
            _lastStableLevel = "";
            _etag = "";
            startedAtMs = 0;
            activeTypes = [];
            loading = true;
        }

        var token = ++_reqToken;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", apiBase + "/alerts/" + encodeURIComponent(rid));
        xhr.timeout = 10000;
        if (_etag)
            xhr.setRequestHeader("If-None-Match", _etag);

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || token !== _reqToken)
                return;
            var now = Date.now();
            nowMs = now;
            if (xhr.status === 304) {
                loading = false;
                errorMessage = "";
                lastCheckedMs = now;
                return;
            }
            if (xhr.status >= 200 && xhr.status < 300) {
                var newTag = xhr.getResponseHeader("ETag");
                if (newTag)
                    _etag = newTag;
                try {
                    var arr = JSON.parse(xhr.responseText);
                    var parsed = Logic.parseRegionStatus(arr, regionName);
                    if (parsed) {
                        applyParsedStatus(parsed);
                        return;
                    }
                } catch (_e) {}
            }
            loading = false;
            level = "offline";
            errorMessage = "HTTP " + xhr.status;
            lastCheckedMs = now;
        };
        xhr.send();
        fetchSummary(Boolean(forceSummary));
    }

    onRegionIdChanged: refresh(false)

    Timer {
        interval: root.pollInterval * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    compactRepresentation: MouseArea {
        id: compactRoot
        implicitWidth: compactRow.implicitWidth + Kirigami.Units.smallSpacing * 2
        implicitHeight: compactRow.implicitHeight + Kirigami.Units.smallSpacing
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.MiddleButton)
                root.refresh(true);
            else
                root.expanded = !root.expanded;
        }

        RowLayout {
            id: compactRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                width: 11
                height: 11
                radius: 6
                color: root.dotColor
                Layout.alignment: Qt.AlignVCenter
            }

            PlasmaComponents3.Label {
                visible: root.showDuration && root.durationText.length > 0
                text: root.durationText
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 19
        Layout.preferredHeight: contentCol.implicitHeight + Kirigami.Units.largeSpacing * 2
        implicitWidth: Layout.preferredWidth
        implicitHeight: Layout.preferredHeight

        ColumnLayout {
            id: contentCol
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing * 2

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing * 1.5

                Rectangle {
                    width: 16
                    height: 16
                    radius: 8
                    color: root.dotColor
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    PlasmaComponents3.Label {
                        text: Logic.levelLabelUk(root.level, root.loading)
                        font.bold: true
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    PlasmaComponents3.Label {
                        text: root.regionOblast
                            ? (root.displayRegion + " · " + root.regionOblast)
                            : root.displayRegion
                        opacity: 0.78
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }

                PlasmaComponents3.ToolButton {
                    text: root.pickerOpen ? "Сховати" : "Змінити"
                    onClicked: {
                        root.pickerOpen = !root.pickerOpen;
                        if (root.pickerOpen)
                            root.ensureRegionsLoaded();
                    }
                }
            }

            ColumnLayout {
                visible: root.pickerOpen
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.TextField {
                    id: popupSearchField
                    Layout.fillWidth: true
                    placeholderText: "Пошук області, району або громади…"
                    onTextChanged: root.updateRegionFilter(text)
                }

                PlasmaComponents3.ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 160

                    ListView {
                        model: root.filteredRegions
                        clip: true
                        delegate: PlasmaComponents3.ItemDelegate {
                            width: ListView.view.width
                            text: modelData.label
                            highlighted: String(modelData.id) === String(root.regionId)
                            onClicked: {
                                Plasmoid.configuration.regionName = modelData.name;
                                Plasmoid.configuration.regionOblast = modelData.parentOblast || "";
                                Plasmoid.configuration.regionId = String(modelData.id);
                                popupSearchField.text = "";
                                root.pickerOpen = false;
                            }
                        }
                    }
                }
            }

            PlasmaComponents3.Label {
                text: Logic.levelDescUk(root.level, root.loading)
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                opacity: 0.88
            }

            PlasmaComponents3.Label {
                visible: root.activeTypes.length > 0
                text: "Загрози: " + Logic.formatThreatsUk(root.activeTypes)
                wrapMode: Text.WordWrap
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.fillWidth: true
            }

            PlasmaComponents3.Label {
                text: {
                    if (root.durationText)
                        return "Триває: " + root.durationText + " (з " + Logic.formatLocalTimeUk(root.startedAtMs, root.nowMs) + ")";
                    if (root.lastAllClearMs > 0)
                        return "Останній відбій: " + Logic.formatLocalTimeUk(root.lastAllClearMs, root.nowMs);
                    return "Останнє оновлення: " + Logic.formatLocalTimeUk(root.lastCheckedMs, root.nowMs);
                }
                opacity: 0.72
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.fillWidth: true
            }

            PlasmaComponents3.Label {
                visible: root.redCount >= 0 || root.yellowCount >= 0
                text: "Україна: червоних — " + Math.max(0, root.redCount) + ", жовтих — " + Math.max(0, root.yellowCount)
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                opacity: 0.8
                Layout.fillWidth: true
            }

            PlasmaComponents3.Label {
                visible: root.errorMessage.length > 0
                text: "Помилка: " + root.errorMessage
                color: Logic.COLORS.red
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Button {
                    text: "Оновити"
                    icon.name: "view-refresh"
                    Layout.fillWidth: true
                    onClicked: root.refresh(true)
                }

                PlasmaComponents3.Button {
                    text: "Параметри"
                    icon.name: "configure"
                    onClicked: {
                        var act = Plasmoid.internalAction("configure");
                        if (act)
                            act.trigger();
                    }
                }
            }

            PlasmaComponents3.Label {
                text: "Тест сповіщення та звуку:"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                opacity: 0.72
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Button {
                    text: "Червона"
                    Layout.fillWidth: true
                    onClicked: root.triggerTest("red")
                }

                PlasmaComponents3.Button {
                    text: "Жовта"
                    Layout.fillWidth: true
                    onClicked: root.triggerTest("yellow")
                }

                PlasmaComponents3.Button {
                    text: "Відбій"
                    Layout.fillWidth: true
                    onClicked: root.triggerTest("clear")
                }
            }
        }
    }
}
