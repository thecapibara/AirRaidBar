import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modals.FileBrowser
import qs.Modules.Plugins
import "./AirRaidLogic.js" as Logic

PluginSettings {
    id: root
    pluginId: "uaAirRaid"

    property var allRegions: []
    property var filteredRegions: []
    property string selectedId: "31"
    property string selectedName: "м. Київ"
    property string selectedOblast: ""
    property string searchQuery: ""
    property bool regionsLoading: false
    property string soundRedPath: ""
    property string soundYellowPath: ""
    property string soundClearPath: ""
    property bool _soundsLoaded: false

    function localFilePath(urlObj) {
        const s = String(urlObj || "");
        if (s.startsWith("file://"))
            return decodeURIComponent(s.slice(7));
        return s;
    }

    function loadSavedRegion() {
        selectedId = String(root.loadValue("regionId", "31"));
        selectedName = String(root.loadValue("regionName", "м. Київ"));
        selectedOblast = String(root.loadValue("regionOblast", ""));
        soundRedPath = String(root.loadValue("soundRedPath", ""));
        soundYellowPath = String(root.loadValue("soundYellowPath", ""));
        soundClearPath = String(root.loadValue("soundClearPath", ""));
        _soundsLoaded = true;
    }

    function setSoundPath(key, path) {
        const clean = String(path || "").replace(/^file:\/\//, "").trim();
        if (key === "soundRedPath")
            soundRedPath = clean;
        else if (key === "soundYellowPath")
            soundYellowPath = clean;
        else if (key === "soundClearPath")
            soundClearPath = clean;
        root.saveValue(key, clean);
    }

    function previewSound(soundKey) {
        let custom = soundClearPath;
        let fallback = "sounds/all_clear.wav";
        if (soundKey === "red") {
            custom = soundRedPath;
            fallback = "sounds/alert_red.wav";
        } else if (soundKey === "yellow") {
            custom = soundYellowPath;
            fallback = "sounds/alert_yellow.wav";
        }
        const fallbackPath = localFilePath(Qt.resolvedUrl(fallback));
        soundTestProcess.command = ["sh", "-c", Logic.SOUND_PLAY_SH, "_", custom.trim(), fallbackPath];
        soundTestProcess.running = true;
    }

    function testNotification(soundKey) {
        const info = Logic.buildTestNotification(soundKey, selectedName);
        previewSound(soundKey);
        if (typeof ToastService !== "undefined" && ToastService) {
            if (soundKey === "red")
                ToastService.showError(info.title, info.body, "", "ua-airraid-test");
            else if (soundKey === "yellow")
                ToastService.showWarning(info.title, info.body, "", "ua-airraid-test");
            else
                ToastService.showInfo(info.title, info.body, "", "ua-airraid-test");
        }
        const shCmd = 'command -v notify-send >/dev/null 2>&1 && notify-send -u "$1" -a "UA Air Raid Alert" "$2" "$3" || true';
        notifyTestProcess.command = ["sh", "-c", shCmd, "_", info.urgency, info.title, info.body];
        notifyTestProcess.running = true;
    }

    FileBrowserModal {
        id: soundFileBrowser
        property string targetKey: ""
        browserTitle: "Оберіть звуковий файл"
        browserIcon: "music_note"
        browserType: "generic"
        filterExtensions: ["*.wav", "*.ogg", "*.flac", "*.mp3", "*.opus"]
        onFileSelected: path => {
            if (targetKey !== "")
                root.setSoundPath(targetKey, path);
        }
    }

    Process {
        id: soundTestProcess
        running: false
    }

    Process {
        id: notifyTestProcess
        running: false
    }

    function applyFilter() {
        const q = searchQuery.trim().toLowerCase();
        const out = [];
        const limit = 25;
        for (let i = 0; i < allRegions.length; i++) {
            const item = allRegions[i];
            if (q === "" || item.searchKey.indexOf(q) !== -1) {
                out.push(item);
                if (out.length >= limit)
                    break;
            }
        }
        filteredRegions = out;
    }

    function loadRegionsJson(url, onFail) {
        regionsLoading = true;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            regionsLoading = false;
            if (xhr.status === 200 || (xhr.status === 0 && xhr.responseText.length > 0)) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    const flat = Logic.flattenRegions(parsed);
                    if (flat.length > 0) {
                        allRegions = flat;
                        applyFilter();
                        return;
                    }
                } catch (e) {}
            }
            if (onFail)
                onFail();
        };
        xhr.send();
    }

    function fetchRegions() {
        const fallbackUrl = Qt.resolvedUrl("regions_snapshot.json");
        loadRegionsJson("https://siren.pp.ua/api/v3/regions", function () {
            loadRegionsJson(fallbackUrl, null);
        });
    }

    function selectRegion(item) {
        selectedId = item.id;
        selectedName = item.name;
        selectedOblast = item.parentOblast;
        root.saveValue("regionId", item.id);
        root.saveValue("regionName", item.name);
        root.saveValue("regionOblast", item.parentOblast);
    }

    Component.onCompleted: {
        Qt.callLater(loadSavedRegion);
        fetchRegions();
    }

    StyledText {
        width: parent.width
        text: "Налаштування «Повітряна тривога»"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    // Current selected location summary
    Rectangle {
        width: parent.width
        height: locCol.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh

        Column {
            id: locCol
            width: parent.width - Theme.spacingM * 2
            x: Theme.spacingM
            y: Theme.spacingM
            spacing: 2

            StyledText {
                text: "Обрана локація"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
            }
            StyledText {
                width: parent.width
                text: root.selectedName + (root.selectedOblast ? (" · " + root.selectedOblast) : "") + " (ID: " + root.selectedId + ")"
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Bold
                color: Theme.primary
                wrapMode: Text.WordWrap
            }
        }
    }

    StyledText {
        width: parent.width
        text: "Пошук області, району або громади"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Medium
        color: Theme.surfaceText
    }

    DTextField {
        id: searchInput
        width: parent.width
        placeholderText: "Наприклад: Бучанський, Київ, Львівський…"
        onTextChanged: {
            root.searchQuery = text;
            root.applyFilter();
        }
    }

    Column {
        width: parent.width
        spacing: Theme.spacingXS

        StyledText {
            visible: root.regionsLoading && root.allRegions.length === 0
            text: "Завантаження списку регіонів…"
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
        }

        Repeater {
            model: root.filteredRegions

            delegate: Rectangle {
                required property var modelData
                width: parent ? parent.width : 300
                height: rowCol.implicitHeight + Theme.spacingS * 2
                radius: Theme.cornerRadius
                color: (modelData.id === root.selectedId) ? Theme.withAlpha(Theme.primary, 0.18) : Theme.surfaceContainer

                Column {
                    id: rowCol
                    width: parent.width - Theme.spacingM * 2
                    x: Theme.spacingM
                    y: Theme.spacingS
                    spacing: 1

                    StyledText {
                        width: parent.width
                        text: modelData.name
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: (modelData.id === root.selectedId) ? Font.Bold : Font.Normal
                        color: (modelData.id === root.selectedId) ? Theme.primary : Theme.surfaceText
                        wrapMode: Text.WordWrap
                    }
                    StyledText {
                        width: parent.width
                        text: (modelData.type === "State" ? "Область / місто" : (modelData.type === "District" ? "Район" : "Громада"))
                            + (modelData.parentOblast ? (" · " + modelData.parentOblast) : "")
                            + (modelData.parentDistrict ? (" · " + modelData.parentDistrict) : "")
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        wrapMode: Text.WordWrap
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectRegion(modelData)
                }
            }
        }
    }

    ToggleSetting {
        settingKey: "showDuration"
        label: "Показувати тривалість тривоги в барі"
        description: "Відображає поруч із кружком час тривоги (наприклад, 14 хв). Оновлюється локально без зайвих запитів до API."
        defaultValue: false
    }

    SliderSetting {
        settingKey: "pollInterval"
        label: "Інтервал опитування API"
        description: "Як часто перевіряти статус на siren.pp.ua (секунди)."
        minimum: 10
        maximum: 60
        unit: "с"
        defaultValue: 15
    }

    ToggleSetting {
        settingKey: "notifyEnabled"
        label: "Системні сповіщення"
        description: "Сповіщення при початку тривоги, зміні рівня (жовтий/червоний) та відбої."
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "soundEnabled"
        label: "Звукові сигнали"
        description: "Відтворювати звуковий сигнал при зміні стану."
        defaultValue: true
    }

    // Custom sounds with native FileBrowserModal picker
    StyledText {
        width: parent.width
        text: "Власні звуки сповіщень"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Підтримуються WAV, OGG, FLAC, MP3, OPUS. Якщо поле порожнє або файл недоступний, автоматично використовується вбудований звук."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    Repeater {
        model: [
            {
                key: "soundRedPath",
                soundKey: "red",
                label: "Червона тривога",
                accent: Logic.COLORS.red,
                fallback: "alert_red.wav",
                val: root.soundRedPath
            },
            {
                key: "soundYellowPath",
                soundKey: "yellow",
                label: "Жовта тривога",
                accent: Logic.COLORS.yellow,
                fallback: "alert_yellow.wav",
                val: root.soundYellowPath
            },
            {
                key: "soundClearPath",
                soundKey: "clear",
                label: "Відбій тривоги",
                accent: Logic.COLORS.clear,
                fallback: "all_clear.wav",
                val: root.soundClearPath
            }
        ]

        delegate: Column {
            required property var modelData
            width: parent ? parent.width : 360
            spacing: Theme.spacingXS

            StyledText {
                text: modelData.label
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
                color: modelData.accent
            }

            DTextField {
                width: parent.width
                text: modelData.val
                placeholderText: "Вбудований (" + modelData.fallback + ")"
                onEditingFinished: {
                    if (root._soundsLoaded)
                        root.setSoundPath(modelData.key, text);
                }
            }

            Row {
                width: parent.width
                spacing: Theme.spacingS

                DButton {
                    text: "Обрати файл"
                    iconName: "folder_open"
                    buttonHeight: 32
                    horizontalPadding: Theme.spacingM
                    backgroundColor: Theme.surfaceContainerHigh
                    textColor: Theme.surfaceText
                    onClicked: {
                        soundFileBrowser.targetKey = modelData.key;
                        soundFileBrowser.open();
                    }
                }

                DButton {
                    text: "▶"
                    buttonHeight: 32
                    horizontalPadding: Theme.spacingM
                    backgroundColor: Theme.surfaceContainerHigh
                    textColor: modelData.accent
                    onClicked: root.previewSound(modelData.soundKey)
                }

                DButton {
                    text: "Скинути"
                    buttonHeight: 32
                    horizontalPadding: Theme.spacingM
                    backgroundColor: Theme.surfaceContainer
                    textColor: Theme.surfaceVariantText
                    visible: modelData.val !== ""
                    onClicked: root.setSoundPath(modelData.key, "")
                }
            }
        }
    }

    // Test notifications section in Settings
    StyledText {
        width: parent.width
        text: "Тест сповіщення та звуку"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Надсилає тестове сповіщення з поміткою, що це тест і реальної загрози немає, та відтворює обраний звук."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    Row {
        width: parent.width
        spacing: Theme.spacingS

        DButton {
            width: (parent.width - Theme.spacingS * 2) / 3
            buttonHeight: 34
            horizontalPadding: Theme.spacingS
            text: "Тест: Червона"
            backgroundColor: Theme.surfaceContainerHigh
            textColor: Logic.COLORS.red
            onClicked: root.testNotification("red")
        }

        DButton {
            width: (parent.width - Theme.spacingS * 2) / 3
            buttonHeight: 34
            horizontalPadding: Theme.spacingS
            text: "Тест: Жовта"
            backgroundColor: Theme.surfaceContainerHigh
            textColor: Logic.COLORS.yellow
            onClicked: root.testNotification("yellow")
        }

        DButton {
            width: (parent.width - Theme.spacingS * 2) / 3
            buttonHeight: 34
            horizontalPadding: Theme.spacingS
            text: "Тест: Відбій"
            backgroundColor: Theme.surfaceContainerHigh
            textColor: Logic.COLORS.clear
            onClicked: root.testNotification("clear")
        }
    }
}
