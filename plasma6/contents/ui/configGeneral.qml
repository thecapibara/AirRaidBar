import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import QtQuick.Controls as QQC2
import org.kde.plasma.plasma5support as Plasma5Support
import "../code/AirRaidLogic.js" as Logic

KCM.SimpleKCM {
    id: page

    property alias cfg_regionId: regionIdField.text
    property string cfg_regionName: ""
    property string cfg_regionOblast: ""
    property alias cfg_pollInterval: pollSpin.value
    property alias cfg_showDuration: showDurationCheck.checked
    property alias cfg_notifyEnabled: notifyCheck.checked
    property alias cfg_soundEnabled: soundCheck.checked
    property alias cfg_soundRedPath: soundRedField.text
    property alias cfg_soundYellowPath: soundYellowField.text
    property alias cfg_soundClearPath: soundClearField.text

    property var allRegions: []
    property var filteredRegions: []

    function shellQuote(str) {
        return "'" + String(str).replace(/'/g, "'\\''") + "'";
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
                page.allRegions = Logic.flattenRegions(parsed);
                page.updateFilter();
            } catch (_e) {}
        }
    }

    function loadRegions() {
        var filePath = decodeURIComponent(Qt.resolvedUrl("../data/regions_snapshot.json").toString().replace(/^file:\/\//, ""));
        regionsReader.connectSource("cat " + shellQuote(filePath));
    }

    function updateFilter() {
        var q = String(searchField.text || "").trim().toLowerCase();
        var out = [];
        for (var i = 0; i < allRegions.length; i++) {
            var item = allRegions[i];
            if (!q || item.searchKey.indexOf(q) !== -1 || item.id === q) {
                out.push(item);
                if (out.length >= 40)
                    break;
            }
        }
        filteredRegions = out;
    }

    Component.onCompleted: loadRegions()

    FileDialog {
        id: soundDialog
        property string targetKey: "red"
        title: "Оберіть звуковий файл"
        nameFilters: ["Аудіо (*.wav *.ogg *.flac *.mp3 *.opus)", "Усі файли (*)"]
        onAccepted: {
            var p = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            if (targetKey === "red")
                soundRedField.text = p;
            else if (targetKey === "yellow")
                soundYellowField.text = p;
            else
                soundClearField.text = p;
        }
    }

    Kirigami.FormLayout {
        QQC2.Label {
            Kirigami.FormData.label: "Обрана локація:"
            text: page.cfg_regionName
                ? (page.cfg_regionName + (page.cfg_regionOblast ? " (" + page.cfg_regionOblast + ")" : "") + " [ID " + page.cfg_regionId + "]")
                : ("ID " + page.cfg_regionId)
            wrapMode: Text.WordWrap
        }

        QQC2.TextField {
            id: regionIdField
            Kirigami.FormData.label: "Region ID:"
            onTextEdited: {
                var target = String(text || "").trim();
                for (var i = 0; i < page.allRegions.length; i++) {
                    if (String(page.allRegions[i].id) === target) {
                        page.cfg_regionName = page.allRegions[i].name;
                        page.cfg_regionOblast = page.allRegions[i].parentOblast || "";
                        return;
                    }
                }
                page.cfg_regionName = "";
                page.cfg_regionOblast = "";
            }
        }

        QQC2.TextField {
            id: searchField
            Kirigami.FormData.label: "Пошук громади:"
            placeholderText: "Введіть область, район або громаду…"
            onTextChanged: page.updateFilter()
        }

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 170

            ListView {
                model: page.filteredRegions
                clip: true
                delegate: QQC2.ItemDelegate {
                    width: ListView.view.width
                    text: modelData.label
                    highlighted: String(modelData.id) === String(page.cfg_regionId)
                    onClicked: {
                        regionIdField.text = String(modelData.id);
                        page.cfg_regionName = modelData.name;
                        page.cfg_regionOblast = modelData.parentOblast || "";
                    }
                }
            }
        }

        QQC2.SpinBox {
            id: pollSpin
            Kirigami.FormData.label: "Інтервал опитування (с):"
            from: 10
            to: 60
        }

        QQC2.CheckBox {
            id: showDurationCheck
            Kirigami.FormData.label: "Тривалість у панелі:"
            text: "Показувати тривалість тривоги поруч із кружком"
        }

        QQC2.CheckBox {
            id: notifyCheck
            Kirigami.FormData.label: "Сповіщення:"
            text: "Надсилати системні сповіщення"
        }

        QQC2.CheckBox {
            id: soundCheck
            Kirigami.FormData.label: "Звук:"
            text: "Відтворювати звуковий сигнал"
        }

        RowLayout {
            Kirigami.FormData.label: "Звук (червона):"
            Layout.fillWidth: true
            QQC2.TextField {
                id: soundRedField
                Layout.fillWidth: true
                placeholderText: "Вбудований alert_red.wav"
            }
            QQC2.Button {
                text: "Обрати"
                onClicked: {
                    soundDialog.targetKey = "red";
                    soundDialog.open();
                }
            }
            QQC2.Button {
                text: "Скинути"
                onClicked: soundRedField.text = ""
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Звук (жовта):"
            Layout.fillWidth: true
            QQC2.TextField {
                id: soundYellowField
                Layout.fillWidth: true
                placeholderText: "Вбудований alert_yellow.wav"
            }
            QQC2.Button {
                text: "Обрати"
                onClicked: {
                    soundDialog.targetKey = "yellow";
                    soundDialog.open();
                }
            }
            QQC2.Button {
                text: "Скинути"
                onClicked: soundYellowField.text = ""
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Звук (відбій):"
            Layout.fillWidth: true
            QQC2.TextField {
                id: soundClearField
                Layout.fillWidth: true
                placeholderText: "Вбудований all_clear.wav"
            }
            QQC2.Button {
                text: "Обрати"
                onClicked: {
                    soundDialog.targetKey = "clear";
                    soundDialog.open();
                }
            }
            QQC2.Button {
                text: "Скинути"
                onClicked: soundClearField.text = ""
            }
        }
    }
}
